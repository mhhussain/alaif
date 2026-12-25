---
title: Gameplay polish pass
type: decision
created: 2026-12-25
updated: 2026-12-25
---

# Gameplay polish pass

Fixes and tuning on top of [[difficulty-design]] and [[word-builder-mode]].

## Fixes
- One bomb can no longer cost two lives when several swipe segments cross it in a frame.
- Word Builder targets match by character, not index: either ل of ليل is valid. Supersedes the index match in [[word-builder-mode]].
- Letters left over when a word completes are spent, so the same swipe cannot lose a life on them.
- Letters cut earlier in a run-ending swipe are banked before the high score is saved.
- Game over shows the best for the mode just played (it always showed Classic).
- Music no longer resumes behind Settings when it was opened from Pause.
- The HUD word sits below the score, which five-letter words overlapped.

## Tuning choices (easy to change)
- `GameRules.lifeRegainCombo` = 5: a swipe of five or more restores one lost life, Classic only.
- Word Builder cluster interval: 2.0 / 1.7 / 1.4 s by score stage (was a flat 2.0).
- A cluster always includes the needed letter when none is in play.
- The finished word is shown joined, with its English meaning. This moves Word Builder past the "aesthetic-only letters" choice in [[alaif-v1-design]]; Classic is unchanged.

## Ideas not built
- Cap how long one swipe can chain: holding a finger down can currently build a very long combo.
- Daily word set, streaks, and a no-lives Zen mode.
- Pronunciation audio on word completion.
- A brief slow-motion moment on chains of five or more.
