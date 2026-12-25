class GameRules {
  static const startingLives = 3;

  /// Letters in one swipe that win back a lost life (classic mode).
  static const lifeRegainCombo = 5;

  int _lives = startingLives;

  int get lives => _lives;
  bool get isGameOver => _lives <= 0;

  void onLetterMissed() => _loseLife();
  void onBombSliced() => _loseLife();

  /// Restores one lost life, never above [startingLives]. Returns whether a
  /// life was actually restored.
  bool regainLife() {
    if (isGameOver || _lives >= startingLives) return false;
    _lives += 1;
    return true;
  }

  void _loseLife() {
    if (_lives > 0) _lives -= 1;
  }

  void reset() => _lives = startingLives;
}
