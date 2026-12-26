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

Choose the highest scored legal move. Resolve ties by first position in menu order. Return the index without mutating the list. Give farms 10 points, just below settlements at 11. Among farms, take the earliest legal tile. Weight upgrades by difficulty, roads by risk and combat by aggression. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road.

## Open Questions

How should these parameters change after balance trials?

---
*This document follows the https://specscore.org/feature-specification*
