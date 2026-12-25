import 'package:alaif/core/arc_motion.dart';
import 'package:alaif/core/game_mode.dart';
import 'package:alaif/core/game_rules.dart';
import 'package:alaif/core/word_list.dart';
import 'package:alaif/game/alaif_game.dart';
import 'package:alaif/game/bomb_component.dart';
import 'package:alaif/game/letter_component.dart';
import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ArcMotion still(double x) =>
    ArcMotion(start: Vector2(x, 300), velocity: Vector2.zero(), gravity: 0);

LetterComponent letterAt(AlaifGame game, String letter, double x, {int? index}) =>
    LetterComponent(
      letter: letter,
      image: game.atlas.imageFor(letter),
      motion: still(x),
      wordIndex: index,
    );

void swipe(AlaifGame game) => game.trySlice(Vector2(0, 300), Vector2(700, 300));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // No audio plugin exists in tests; stub its channels.
  for (final name in const [
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
  ]) {
    binding.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every word has a meaning', () {
    for (final w in [...threeLetterWords, ...fourLetterWords, ...fiveLetterWords]) {
      expect(wordMeanings[w], isNotNull, reason: w);
    }
  });

  test('regainLife restores a lost life but never exceeds the maximum', () {
    final rules = GameRules();
    expect(rules.regainLife(), isFalse);
    rules.onBombSliced();
    expect(rules.regainLife(), isTrue);
    expect(rules.lives, GameRules.startingLives);
  });

  testWithGame<AlaifGame>('one bomb never costs two lives', AlaifGame.new,
      (game) async {
    game.startGame();
    game.add(BombComponent(motion: still(100)));
    game.update(0);
    swipe(game);
    swipe(game);
    expect(game.rules.lives, 2);
  });

  testWithGame<AlaifGame>('a repeated letter is accepted at either position',
      AlaifGame.new, (game) async {
    game.startGame(mode: GameMode.wordBuilder);
    game.wordState.setWord('ليل');
    game.add(letterAt(game, 'ل', 100, index: 2));
    game.update(0);
    swipe(game);
    expect(game.wordState.targetIndex, 1);
    expect(game.rules.lives, 3);
  });

  testWithGame<AlaifGame>('finishing a word ignores leftovers in the same swipe',
      AlaifGame.new, (game) async {
    game.startGame(mode: GameMode.wordBuilder);
    game.wordState
      ..setWord('بيت')
      ..advanceTarget()
      ..advanceTarget();
    game.add(letterAt(game, 'ت', 100, index: 2));
    game.add(letterAt(game, 'ب', 300, index: 0));
    game.update(0);
    swipe(game);
    expect(game.isWordPaused, isTrue);
    expect(game.rules.lives, 3);
  });

  testWithGame<AlaifGame>('a fatal swipe still banks its letters',
      AlaifGame.new, (game) async {
    game.startGame();
    game.rules
      ..onBombSliced()
      ..onBombSliced();
    game.add(letterAt(game, 'ب', 100));
    game.add(BombComponent(motion: still(300)));
    game.update(0);
    swipe(game);
    expect(game.isPlaying, isFalse);
    expect(game.scoreState.score, 10);
    expect(await game.newBest, isTrue);
    expect(await game.highScores.read(), 10);
  });

  testWithGame<AlaifGame>('a five-letter swipe restores a lost life',
      AlaifGame.new, (game) async {
    game.startGame();
    game.rules.onBombSliced();
    for (var i = 0; i < 5; i++) {
      game.add(letterAt(game, 'ب', 60.0 + i * 100));
    }
    game.update(0);
    swipe(game);
    game.endSwipe();
    expect(game.rules.lives, 3);
  });

  testWithGame<AlaifGame>('back steps out one level at a time', AlaifGame.new,
      (game) async {
    expect(game.handleBack(), isFalse); // menu: leave the app
    game.startGame();
    expect(game.handleBack(), isTrue);
    expect(game.overlays.isActive('paused'), isTrue);
    expect(game.handleBack(), isTrue);
    expect(game.paused, isFalse);
  });
}
