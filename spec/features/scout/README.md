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

Choose the highest scored legal move. Resolve ties by first position in menu order. Return the index without mutating the list. Give farms and city improvements 10 points each, just below settlements at 11. Rank every legal improvement equally regardless of its track, target level or bot settings. Take the earliest top-scoring offer, including ties between improvements and farms. Weight city and metropolis upgrades by difficulty, roads by risk and combat by aggression. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road and improvements competing with a city or farm. Check real improvement tuples for each track and target level. Changing only those fields must preserve the earliest winning position.

## Open Questions

How should these parameters change after balance trials?

---
*This document follows the https://specscore.org/feature-specification*
