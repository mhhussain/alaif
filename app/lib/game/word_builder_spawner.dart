import 'dart:math';

import 'package:flame/components.dart';

import '../core/difficulty_curve.dart';
import 'alaif_game.dart';
import 'launch_arc.dart';
import 'letter_component.dart';

class WordBuilderSpawner extends Component with HasGameReference<AlaifGame> {
  WordBuilderSpawner({Random? random}) : _random = random ?? Random();

  /// Seconds between clusters, tightening with the same score stages that
  /// lengthen the words.
  static double clusterIntervalFor(int score) => switch (stageFor(score)) {
        kCalm => 2.0,
        kBrisk => 1.7,
        _ => 1.4,
      };

  // Spec proposed [1, 3, 5]; 5-glyph clusters crowded small screens after
  // on-device tuning, so capped at 3.
  static const _clusterSizes = [1, 3];

  final Random _random;
  double _untilNext = 0.5;

  @override
  void update(double dt) {
    if (!game.isPlaying || game.isWordPaused) return;
    _untilNext -= dt;
    if (_untilNext <= 0) {
      _spawnCluster();
      _untilNext = clusterIntervalFor(game.scoreState.score);
    }
  }

  void _spawnCluster() {
    final word = game.wordState.currentWord;
    if (word.isEmpty || game.wordState.wordComplete) return;
    final size = _clusterSizes[_random.nextInt(_clusterSizes.length)];
    for (var i = 0; i < size; i++) {
      // If no copy of the needed letter is in play, send one now, so the
      // player is never left waiting on luck.
      final wordIndex = i == 0 && !_targetInPlay
          ? game.wordState.targetIndex
          : _random.nextInt(word.length);
      _spawnLetter(word[wordIndex], wordIndex);
    }
  }

  bool get _targetInPlay => game.children
      .whereType<LetterComponent>()
      .any((l) => !l.sliced && game.isTargetLetter(l));

  void _spawnLetter(String letter, int wordIndex) {
    game.add(LetterComponent(
      letter: letter,
      image: game.atlas.imageFor(letter),
      motion: randomLaunchArc(game.size, _random),
      targetSize: randomGlyphTargetSize(_random),
      random: _random,
      wordIndex: wordIndex,
    ));
  }
}
