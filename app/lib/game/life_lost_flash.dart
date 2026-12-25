import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../ui/design_tokens.dart';
import 'alaif_game.dart';

/// Brief seal-red vignette at the screen edges when a life is lost. The
/// center stays clear so letters in play remain readable.
class LifeLostFlash extends PositionComponent with HasGameReference<AlaifGame> {
  LifeLostFlash() : super(priority: 85);

  static const maxAlpha = 0.35;

  double _ageMs = 0;

  @override
  void update(double dt) {
    _ageMs += dt * 1000;
    if (_ageMs >= AlaifMotion.lifeLostFlashMs) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final t = (_ageMs / AlaifMotion.lifeLostFlashMs).clamp(0.0, 1.0);
    final rect = ui.Rect.fromLTWH(0, 0, game.size.x, game.size.y);
    canvas.drawRect(
      rect,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          rect.center,
          rect.longestSide * 0.6,
          [
            AlaifColors.lifeLost.withValues(alpha: 0),
            AlaifColors.lifeLost.withValues(alpha: maxAlpha * (1 - t)),
          ],
          const [0.55, 1.0],
        ),
    );
  }
}
