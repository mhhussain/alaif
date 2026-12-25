import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../ui/design_tokens.dart';
import 'alaif_game.dart';

/// Word Builder payoff: the finished word in its joined form with its English
/// meaning beneath, held briefly and then faded out.
class WordCallout extends PositionComponent with HasGameReference<AlaifGame> {
  WordCallout({required this.word, required this.meaning})
      : super(priority: 95);

  static const durationMs = 1300.0;
  static const _fadeFrom = 0.6;

  final String word;
  final String meaning;
  double _ageMs = 0;
  late final TextPainter _wordPainter;
  late final TextPainter _meaningPainter;

  @override
  void onLoad() {
    _wordPainter = TextPainter(
      text: TextSpan(
        text: word,
        style: AlaifType.titleArabic.copyWith(fontSize: 72),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    _meaningPainter = TextPainter(
      text: TextSpan(text: meaning, style: AlaifType.subheading),
      textDirection: TextDirection.ltr,
    )..layout();
    position = Vector2(game.size.x / 2, game.size.y * 0.38);
  }

  @override
  void onRemove() {
    _wordPainter.dispose();
    _meaningPainter.dispose();
    super.onRemove();
  }

  @override
  void update(double dt) {
    _ageMs += dt * 1000;
    if (_ageMs >= durationMs) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final t = (_ageMs / durationMs).clamp(0.0, 1.0);
    final alpha = t < _fadeFrom ? 1.0 : 1 - (t - _fadeFrom) / (1 - _fadeFrom);
    canvas.saveLayer(
      null,
      ui.Paint()..color = const ui.Color(0xFF000000).withValues(alpha: alpha),
    );
    _wordPainter.paint(
      canvas,
      ui.Offset(-_wordPainter.width / 2, -_wordPainter.height),
    );
    _meaningPainter.paint(canvas, ui.Offset(-_meaningPainter.width / 2, 8));
    canvas.restore();
  }
}
