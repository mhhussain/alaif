import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, EdgeInsets, SizedBox;

import '../core/difficulty_curve.dart';
import '../core/game_rules.dart';
import '../core/glyph_atlas.dart';
import '../core/hit_test.dart';
import '../core/ink_particles.dart';
import '../core/score_state.dart';
import '../services/audio_service.dart';
import '../services/haptics_service.dart';
import '../services/high_score_store.dart';
import '../services/settings.dart';
import '../ui/design_tokens.dart';
import 'bomb_component.dart';
import 'combo_callout.dart';
import 'ink_burst_component.dart';
import 'letter_component.dart';
import 'blade_trail.dart';
import 'hud.dart';
import 'paper_background.dart';
import 'sliced_halves.dart';
import 'spawner.dart';
import 'surge_scheduler.dart';
import '../core/game_mode.dart';
import '../core/word_list.dart';
import '../core/word_state.dart';
import 'life_lost_flash.dart';
import 'word_builder_spawner.dart';
import 'word_callout.dart';

class AlaifGame extends FlameGame {
  AlaifGame({
    HighScoreStore? highScores,
    AudioService? audio,
    HapticsService? haptics,
    SettingsStore? settings,
    Random? random,
  })  : highScores = highScores ?? HighScoreStore(),
        audio = audio ?? AudioService(),
        haptics = haptics ?? HapticsService(),
        settings = settings ?? SettingsStore(),
        _random = random ?? Random();

  final GlyphAtlas atlas = GlyphAtlas();

  /// Device safe-area insets (notch/status bar/gesture nav), set from
  /// `MediaQuery` by the widget that builds the `GameWidget`. Used by [Hud]
  /// to keep score/lives clear of screen cutouts now that the game canvas
  /// paints edge-to-edge (no `SafeArea` ancestor).
  EdgeInsets safePadding = EdgeInsets.zero;

  final ScoreState scoreState = ScoreState();
  final GameRules rules = GameRules();
  final HighScoreStore highScores;
  final AudioService audio;
  final HapticsService haptics;
  final SettingsStore settings;
  String _settingsReturnOverlay = 'menu';
  final Random _random;
  GameMode _mode = GameMode.classic;
  GameMode get mode => _mode;
  final WordState wordState = WordState();
  double _wordPauseRemaining = 0;
  bool get isWordPaused => _wordPauseRemaining > 0;
  Vector2? _lastSlicePosition;

  /// Difficulty stage last announced to the player (classic mode).
  Stage _announcedStage = kCalm;

  /// Completes with whether the finished run set a new best for its mode.
  /// Null until a run has ended.
  Future<bool>? newBest;

  /// Remaining real-time milliseconds of the current hit-stop. While > 0,
  /// [update] scales the simulation `dt` by [AlaifMotion.hitStopScale].
  double _hitStopRemainingMs = 0;

  bool _playing = false;
  bool get isPlaying => _playing;

  bool _hudInstalled = false;

  @override
  Color backgroundColor() => AlaifColors.paper;

  @override
  Future<void> onLoad() async {
    await atlas.load();
    audio.enabled = await settings.soundEnabled();
    audio.musicEnabled = await settings.musicEnabled();
    haptics.enabled = await settings.hapticsEnabled();
    unawaited(audio.preload()); // fire-and-forget; failures are silent
    unawaited(audio.playBackgroundMusic()); // fire-and-forget; failures are silent
    await add(PaperBackground());
    // Register fallback builders so overlays.add/isActive work in test
    // environments where no GameWidget overlay entries are provided.
    for (final name in const [
      'menu',
      'gameOver',
      'paused',
      'controls',
      'howTo',
      'settings',
    ]) {
      if (!overlays.registeredOverlays.contains(name)) {
        overlays.addEntry(name, (_, _) => const SizedBox.shrink());
      }
    }
    overlays.add('menu');
  }

  void startGame({GameMode mode = GameMode.classic}) {
    _mode = mode;
    scoreState.reset();
    rules.reset();
    wordState.reset();
    _wordPauseRemaining = 0;
    _hitStopRemainingMs = 0;
    _lastSlicePosition = null;
    _announcedStage = kCalm;
    newBest = null;
    _clearGameplayComponents();
    if (_mode == GameMode.wordBuilder) {
      add(WordBuilderSpawner());
      _startNextWord();
    } else {
      add(Spawner());
      add(SurgeScheduler());
    }
    if (!_hudInstalled) {
      _hudInstalled = true;
      add(BladeTrail());
      add(Hud());
    }
    if (paused) {
      resumeEngine();
      audio.resumeBackgroundMusic();
    }
    _playing = true;
    overlays.remove('menu');
    overlays.remove('gameOver');
    overlays.remove('paused');
    overlays.add('controls');
  }

  void _startNextWord() {
    final bucket = scoreState.score < 300
        ? threeLetterWords
        : scoreState.score < 900
            ? fourLetterWords
            : fiveLetterWords;
    // Never serve the same word twice in a row.
    final previous = wordState.currentWord;
    final choices = bucket.where((w) => w != previous).toList();
    wordState.setWord(choices[_random.nextInt(choices.length)]);
  }

  void _completeWord() {
    scoreState.addPoints(wordState.pointsForCurrentWord);
    for (final letter in children.whereType<LetterComponent>().toList()) {
      // Removal is deferred by Flame, so also mark the leftovers as spent:
      // the rest of this swipe must not count them as wrong cuts.
      letter.sliced = true;
      letter.removeFromParent();
    }
    add(WordCallout(
      word: wordState.currentWord,
      meaning: wordMeanings[wordState.currentWord] ?? '',
    ));
    audio.playCombo();
    _wordPauseRemaining = 0.5;
  }

  /// Whether [letter] is the one the player should cut now. Compares the
  /// character, not the index, so either ل of ليل is accepted.
  bool isTargetLetter(LetterComponent letter) =>
      !wordState.wordComplete && letter.letter == wordState.currentTarget;

  /// Called by BladeTrail for each new swipe segment.
  void trySlice(Vector2 from, Vector2 to) {
    if (!_playing) return;
    for (final letter in children.whereType<LetterComponent>().toList()) {
      if (!_playing) return; // a wrong cut may have ended the run
      if (letter.sliced) continue;
      if (segmentHitsCircle(from, to, letter.position, letter.hitRadius)) {
        if (_mode == GameMode.wordBuilder) {
          _sliceLetterWordBuilder(letter, from, to);
        } else {
          _sliceLetter(letter, from, to);
        }
      }
    }
    if (_mode == GameMode.classic) {
      for (final bomb in children.whereType<BombComponent>().toList()) {
        if (!_playing) return;
        if (bomb.sliced) continue;
        if (segmentHitsCircle(from, to, bomb.position, bomb.hitRadius)) {
          add(InkBurstComponent(particles: spawnBombBurst(bomb.position, _random)));
          bomb.sliced = true;
          bomb.removeFromParent();
          rules.onBombSliced();
          haptics.onBomb();
          audio.playBomb();
          add(LifeLostFlash());
          _checkGameOver();
        }
      }
    }
  }

  /// Called by BladeTrail when the finger lifts. A 3+ chain earns gold dust
  /// at the last cut plus the centered combo callout (spec §4.3).
  void endSwipe() {
    final hits = scoreState.hitsInSwipe;
    scoreState.endSwipe();
    if (!_playing) return;
    _announceStage();
    if (hits < ScoreState.comboThreshold) return;
    final at = _lastSlicePosition;
    if (at != null) {
      add(InkBurstComponent(particles: spawnComboBurst(at, _random)));
    }
    final healed =
        hits >= GameRules.lifeRegainCombo && rules.regainLife();
    final text = ComboCallout.comboText(hits);
    add(ComboCallout(text: healed ? '$text · life restored' : text));
    audio.playCombo();
  }

  /// Names the new stage once when the score crosses into it, so the jump in
  /// pace reads as progress.
  void _announceStage() {
    if (_mode != GameMode.classic) return;
    final stage = stageFor(scoreState.score);
    if (stage.name == _announcedStage.name) return;
    _announcedStage = stage;
    add(ComboCallout(text: stage.name, centerY: 210, durationMs: 1400));
  }

  /// Shared upward "pop" velocity (px/s) added to both halves' separation.
  static final Vector2 _halfPopVelocity = Vector2(0, -100);

  void _sliceLetter(LetterComponent letter, Vector2 swipeFrom, Vector2 swipeTo) {
    letter.sliced = true;
    scoreState.registerHit();
    haptics.onSlice();
    audio.playSlice();
    _hitStopRemainingMs = AlaifMotion.hitStopMs.toDouble();
    letter.removeFromParent();
    _lastSlicePosition = letter.position.clone();
    add(InkBurstComponent(
      particles: spawnCutBurst(letter.position, _random),
    ));

    _addHalves(letter, swipeFrom, swipeTo);
  }

  /// Throws the two cut halves of [letter] apart along the swipe.
  void _addHalves(LetterComponent letter, Vector2 swipeFrom, Vector2 swipeTo) {
    // Cut direction follows the swipe in WORLD space; degenerate
    // (zero-length) segments fall back to a horizontal cut. The cut always
    // passes through the card's center (the component's local center,
    // size / 2).
    final swipeVector = swipeTo - swipeFrom;
    final worldCutDirection = swipeVector.length2 > 0
        ? (swipeVector.clone()..normalize())
        : Vector2(1, 0);
    final cutCenter = letter.size / 2;

    // SlicedHalf clips in the letter's local (unrotated) frame, so rotate the
    // world-space cut direction by -letter.angle to get the direction in that
    // frame. This keeps the baked clip line aligned with the swipe as drawn,
    // even though the letter (and thus its halves) may be tilted.
    final letterAngle = letter.angle;
    final localCutDirection = rotateVector(worldCutDirection, -letterAngle);

    // Halves separate perpendicular to the cut line, with an impulse scaled
    // by the swipe segment's length (a proxy for swipe speed), clamped, plus
    // a shared upward pop. This separation is computed in WORLD space so the
    // halves fly apart relative to the actual swipe regardless of the
    // letter's rotation.
    final worldPerp = Vector2(-worldCutDirection.y, worldCutDirection.x);
    final separationSpeed = (AlaifMotion.cutSeparationBaseSpeed +
            swipeVector.length * AlaifMotion.cutSeparationSwipeScale)
        .clamp(AlaifMotion.cutSeparationBaseSpeed, AlaifMotion.cutSeparationMaxSpeed);

    final cutoff = size.y + 200;
    add(SlicedHalf(
      image: letter.image,
      startPosition: letter.position,
      velocity: worldPerp * separationSpeed + _halfPopVelocity,
      topHalf: true,
      removeBelowY: cutoff,
      displaySize: letter.size.clone(),
      cutCenter: cutCenter,
      cutDirection: localCutDirection,
      angle: letterAngle,
    ));
    add(SlicedHalf(
      image: letter.image,
      startPosition: letter.position,
      velocity: -worldPerp * separationSpeed + _halfPopVelocity,
      topHalf: false,
      removeBelowY: cutoff,
      displaySize: letter.size.clone(),
      cutCenter: cutCenter,
      cutDirection: localCutDirection,
      angle: letterAngle,
    ));
  }

  void _sliceLetterWordBuilder(
      LetterComponent letter, Vector2 swipeFrom, Vector2 swipeTo) {
    letter.sliced = true;
    letter.removeFromParent();
    add(InkBurstComponent(particles: spawnCutBurst(letter.position, _random)));

    _addHalves(letter, swipeFrom, swipeTo);

    if (isTargetLetter(letter)) {
      haptics.onSlice();
      audio.playSlice();
      _hitStopRemainingMs = AlaifMotion.hitStopMs.toDouble();
      wordState.advanceTarget();
      if (wordState.wordComplete) _completeWord();
    } else {
      haptics.onBomb();
      audio.playBomb();
      rules.onLetterMissed();
      add(LifeLostFlash());
      _checkGameOver();
    }
  }

  @override
  void update(double dt) {
    // Check positions before super.update so that externally-mutated positions
    // (e.g. in tests) are visible before child update() resets them via ArcMotion.
    if (_playing) {
      if (_mode == GameMode.wordBuilder && _wordPauseRemaining > 0) {
        _wordPauseRemaining -= dt;
        if (_wordPauseRemaining <= 0) {
          _startNextWord();
        }
      }

      for (final letter in children.whereType<LetterComponent>().toList()) {
        if (!letter.entered && letter.position.y < size.y) letter.entered = true;
        if (letter.sliced) continue;
        if (letter.entered && letter.position.y > size.y + 120) {
          letter.removeFromParent();
          if (_mode == GameMode.classic ||
              isTargetLetter(letter)) {
            rules.onLetterMissed();
            add(LifeLostFlash());
            haptics.onMiss();
            audio.playMiss();
            _checkGameOver();
          }
        }
      }
      // Bomb miss check (classic only — no bombs in WB mode)
      if (_mode == GameMode.classic) {
        for (final bomb in children.whereType<BombComponent>().toList()) {
          if (!bomb.entered && bomb.position.y < size.y) bomb.entered = true;
          if (bomb.entered && bomb.position.y > size.y + 120) {
            bomb.removeFromParent();
          }
        }
      }
    }

    // Hit-stop: a brief slowdown of the simulation on a successful slice, for
    // impact. The countdown itself uses the real (unscaled) dt so it always
    // recovers, even at very low frame rates.
    if (_hitStopRemainingMs > 0) {
      _hitStopRemainingMs -= dt * 1000;
      super.update(dt * AlaifMotion.hitStopScale);
      return;
    }
    super.update(dt);
  }

  void _checkGameOver() {
    if (!rules.isGameOver || !_playing) return;
    _playing = false;
    scoreState.endSwipe(); // bank letters cut earlier in the fatal swipe
    newBest = highScores.submit(scoreState.score, mode: _mode);
    overlays.remove('controls');
    overlays.add('gameOver');
  }

  void pauseGame() {
    if (!_playing || paused) return;
    pauseEngine();
    audio.pauseBackgroundMusic();
    overlays.remove('controls');
    overlays.add('paused');
  }

  void resumeFromPause() {
    overlays.remove('paused');
    overlays.add('controls');
    resumeEngine();
    audio.resumeBackgroundMusic();
  }

  void openHowTo() {
    overlays.remove('menu');
    overlays.add('howTo');
  }

  void closeHowTo() {
    overlays.remove('howTo');
    overlays.add('menu');
  }

  /// [from] is the overlay to return to on [closeSettings]: 'menu' or 'paused'.
  void openSettings({required String from}) {
    _settingsReturnOverlay = from;
    overlays.remove(from);
    overlays.add('settings');
  }

  void closeSettings() {
    overlays.remove('settings');
    overlays.add(_settingsReturnOverlay);
  }

  /// Android back: step out one level at a time. Returns false on the menu,
  /// where the caller should leave the app.
  bool handleBack() {
    if (overlays.isActive('settings')) {
      closeSettings();
    } else if (overlays.isActive('howTo')) {
      closeHowTo();
    } else if (overlays.isActive('paused')) {
      resumeFromPause();
    } else if (overlays.isActive('gameOver')) {
      quitToMenu();
    } else if (_playing) {
      pauseGame();
    } else {
      return false;
    }
    return true;
  }

  /// Remove all run-scoped components (glyphs, halves, spawners, schedulers).
  void _clearGameplayComponents() {
    children
        .where((c) =>
            c is LetterComponent ||
            c is BombComponent ||
            c is SlicedHalf ||
            c is ComboCallout ||
            c is WordCallout ||
            c is LifeLostFlash ||
            c is Spawner ||
            c is SurgeScheduler ||
            c is WordBuilderSpawner)
        .toList()
        .forEach((c) => c.removeFromParent());
  }

  /// Abandon the current run (from pause or game over) and show the menu.
  void quitToMenu() {
    _playing = false;
    if (paused) resumeEngine();
    _clearGameplayComponents();
    overlays.remove('paused');
    overlays.remove('gameOver');
    overlays.remove('controls');
    overlays.add('menu');
  }

  @override
  void lifecycleStateChange(AppLifecycleState state) {
    super.lifecycleStateChange(state);
    if (state != AppLifecycleState.resumed) {
      pauseGame();
      audio.pauseBackgroundMusic();
    } else if (!paused && !overlays.isActive('paused')) {
      audio.resumeBackgroundMusic();
    }
  }
}

/// Rotates [v] by [angle] radians using Flame's rotation convention (positive
/// angle is clockwise in screen space, matching [PositionComponent.angle] /
/// `Matrix4.rotateZ`). Returns a new vector; [v] is not mutated.
Vector2 rotateVector(Vector2 v, double angle) {
  final cosA = cos(angle);
  final sinA = sin(angle);
  return Vector2(
    cosA * v.x - sinA * v.y,
    sinA * v.x + cosA * v.y,
  );
}
