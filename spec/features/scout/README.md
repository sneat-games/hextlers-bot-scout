---
format: https://specscore.org/feature-specification
status: Implementing
---

# Feature: Scout bot

> [SpecsCore.**Studio**](https://specscore.studio): | [Explore](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=explore) | [Edit](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=edit) | [Ask question](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=ask) | [Request change](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=request-change) |
**Status:** Implementing
**Source Ideas:** —

## Summary

Choose a legal action from a visible menu.

## Problem

Players need reproducible decisions without secret information or an extra turn.

## Behavior

#### REQ: choose

Choose the highest scored legal move. Resolve ties by first position in menu order. Return the index without mutating the list. Give farms and city improvements 10 points each, just below settlements at 11. Rank every legal improvement equally regardless of its track, target level or bot settings. Take the earliest top-scoring offer, including ties between improvements and farms. Weight city and metropolis upgrades by difficulty, roads by risk and combat by aggression. At Bold risk, a road scores 11 and outranks a city improvement. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

Before the roll, score Emergency Timber (`timber`) at 9 and keeping it (`wait`) at 1. Play the card whenever offered. The host supplies the permitted choices and handles the private eligibility check. Scout receives only its own menu and settings. After the roll, `wait` ends the turn. Use a fresh menu for each decision.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road and improvements competing with a city or farm. Check real improvement tuples on each pair of distinct tracks. Vary both target levels independently from one to five. Changing only those fields must preserve the earliest winning position.

**Given** any bot settings, **when** the pre-roll menu contains only `wait`, **then** choose index 0. With `timber` appended, choose index 1. Confirm that at Bold risk a road beats an earlier city improvement.

## Open Questions

How should these parameters change after balance trials?

---
*This document follows the https://specscore.org/feature-specification*
