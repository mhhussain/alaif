import 'package:flutter/material.dart';

import '../core/score_format.dart';
import '../game/alaif_game.dart';
import 'design_tokens.dart';

/// Game over (spec §4.5): bottom-anchored "The blade rests", final score,
/// BEST / BEST COMBO stat columns split by a hairline, Play again + Main menu.
class GameOverOverlay extends StatelessWidget {
  const GameOverOverlay({super.key, required this.game});

  final AlaifGame game;

  /// Best for the mode just played, read after this run's score is stored.
  Future<int> _best() async {
    await game.newBest;
    return game.highScores.read(mode: game.mode);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AlaifSpacing.screenPad,
          vertical: AlaifSpacing.xl,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      const Text(
                        'The blade rests',
                        style: AlaifType.combo,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AlaifSpacing.lg),
                      FutureBuilder<bool>(
                        future: game.newBest,
                        builder: (context, snapshot) => Text(
                          snapshot.data ?? false ? 'NEW BEST' : 'FINAL SCORE',
                          style: snapshot.data ?? false
                              ? AlaifType.label.copyWith(color: AlaifColors.gold)
                              : AlaifType.label,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: AlaifSpacing.xs),
                      Text(
                        formatScore(game.scoreState.score),
                        style: AlaifType.scoreLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AlaifSpacing.xl),
                      IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  const Text('BEST', style: AlaifType.label),
                                  const SizedBox(height: AlaifSpacing.xs),
                                  FutureBuilder<int>(
                                    future: _best(),
                                    builder: (context, snapshot) => Text(
                                      formatScore(snapshot.data ?? 0),
                                      style: AlaifType.scoreHud.copyWith(
                                        fontSize: 24,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const VerticalDivider(color: AlaifColors.hairline),
                            Expanded(
                              child: Column(
                                children: [
                                  const Text(
                                    'BEST COMBO',
                                    style: AlaifType.label,
                                  ),
                                  const SizedBox(height: AlaifSpacing.xs),
                                  Text(
                                    formatScore(game.scoreState.bestCombo),
                                    style: AlaifType.scoreHud.copyWith(
                                      fontSize: 24,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AlaifSpacing.xxl),
                      ElevatedButton(
                        onPressed: () => game.startGame(mode: game.mode),
                        child: const Text('Play again'),
                      ),
                      const SizedBox(height: AlaifSpacing.md),
                      OutlinedButton(
                        onPressed: game.quitToMenu,
                        child: const Text('Main menu'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
