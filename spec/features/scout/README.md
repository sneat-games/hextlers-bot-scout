---
format: https://specscore.org/feature-specification
status: Implementing
---

# Feature: Scout bot

> [SpecsCore.**Studio**](https://specscore.studio): | [Explore](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=explore) | [Edit](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=edit) | [Ask question](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=ask) | [Request change](https://specscore.studio/app/github.com/sneat-games/hextlers-bot-scout/spec/features/scout?op=request-change) |
**Status:** Implementing
**Source Ideas:** —

## Summary

Choose an ordinary action from a visible menu and negotiate exchanges with other seats or the bank.

## Problem

Players need reproducible decisions without secret information or an extra turn.

## Behavior

#### REQ: choose

Choose the highest scored legal move. Resolve equal scores by board value when supplied, then by first position in menu order. Return the index without mutating the list. Give farms and city improvements 10 points each, just below settlements at 11. Rank every legal improvement equally regardless of its track, target level or bot settings. Take the earliest top-scoring offer, including ties between improvements and farms. Weight city and metropolis upgrades by difficulty, roads by risk and combat by aggression. At Bold risk, a road scores 11 and outranks a city improvement. All settings range from one through three. Require one fresh host snapshot and one second per operation. The host checks settings and legal moves and enforces pacing.

Before the roll, score Emergency Timber (`timber`) at 9 and keeping it (`wait`) at 1. Play the card whenever offered. The host supplies the permitted choices and handles the private eligibility check. The ordinary chooser receives its own menu, settings and optionally the public board described below. After the roll, `wait` ends the turn. Use a fresh menu for each decision.

For placed games the host can pass a sixth argument with the active player, public site owners and building levels, incident productive tiles per corner (resource, roll, commodity eligibility), edges, road owners, remaining road stock and opening status. Never include hands or future rolls. Count four points per way to roll a tile number, or six for a city commodity tile. Add seven per distinct new resource and three per distinct new number compared with owned homes. Prefer opening sites with a productive two-edge exit, adding 100 and one sixth of the best exit value rounded down. Rank upgrades against the other owned homes, excluding the upgraded site from existing coverage.

Consider only unused edges leading out of the existing network through empty corners. Target a productive corner outside the network with no adjacent building. Stop each path at its first productive destination. Look ahead up to three new roads within stock and divide target value by distance, rounding down. Skip paid roads without a destination and save for a settlement once a productive site on the existing network can be settled. The host limits road pieces and does not have a separate settlement stock. On a compulsory opening menu with no viable route take the first legal road. Recompute after each move. A later opponent may block a previously viable plan.

Score a wall at 9. On a seven, the host may instead offer only mandatory discards. Score each discard at 1 and take the first menu entry each time, so the provider can put the most plentiful kind first. Never infer the contents of other hands.

Score a legal progress card play (`progress-play`) at 8, including before the roll. Score knight activation (`activate`) at `4 + 2 × aggression`, the same as promotion. Score by action kind, independent of the card ID or knight location.

A provider may interrupt a turn with a dedicated progress choice, including one for another seat. For optional free roads call `choose(menu,level,risk,aggression,pending=True,board=board)` with pass at index zero. Use the same path scoring, exclude destinations adjacent to an already reached productive settlement site, and pass if no path qualifies. Otherwise the host calls `choose(menu,level,risk,aggression,pending=True)` with only the responder's fresh legal menu. Require at least one choice and select index zero. The provider orders that menu, so Scout does not need to understand its choice names, private payloads or randomness. The host supplies any required samples when committing the selected choice.

#### REQ: market

Use the same script and `trade(view,level,risk,aggression)` policy across settings. After rolling, the host supplies a read-only projection of Scout’s seat, active seat, own hand, eligible partners, own ordinary menu, enabled kinds, rates, revision, offer count and any addressed offer. Only the active proposer needs other players’ responses. Only voluntary replies reveal terms. Exclude other hands, private menus and future draws. Standard checks offer validity and settlement. The host enforces roles, turn timing, a fresh decision after at least one second per operation and the settings bounds.

The host calls `trade` by convention alongside the manifest's `choose` action. Use nine counts for hands, rates and trade baskets in wood, stone, brick, iron, grain, wool, paper, coin and cloth order. Zero rates indicate disabled kinds. Grain and wool are enabled in both modes, iron requires Iron World and the last three slots hold Cities & Knights commodities. Both baskets always describe what the active seat gives and takes. Return one command with the current market revision or no command. With no offer, no command allows the ordinary chooser to act. With outstanding replies it means wait.

1. Defer a new trade if a settlement, city, metropolis, farm, improvement, wall, compulsory discard or attack (including capture or defeat) is available. Otherwise reserve enough for either a road plus a settlement or a city. Aim for two wood, three stone, two grain, one wool, two brick and one iron when enabled. In that priority order, choose the first shortage and break ties for the largest surplus. Exclude commodities from proposals. With both a shortage and a surplus, send one card for one to all eligible partners at most once per turn. With no partners or after sending, buy one from the bank only when the surplus covers the quoted 2, 3 or 4 cards. Spend only that surplus. Each bank purchase reduces total cards.
2. Answer only an addressed pending offer. For a flexible invitation, offer spare cards in enabled order, retaining one of each paid kind, or pass if short. For flexible receipts request the first enabled kind outside the payment. Submit only concrete terms. Accept the exact baskets when Scout receives at least as many cards as it pays and retains at least one of each kind it pays. Otherwise counter with one of the first offered kind for one of the first requested kind that Scout holds at least twice. Pass if this is impossible.
3. As proposer, wait for every addressed response. Among offers that supply the requested card, pay only in the originally offered kind. Keep the target supply and spend strictly less than the bank quote. Accept the lowest price, choosing the earliest invited seat on ties. Cancel when none qualifies. Standard checks funds again and transfers the cards.

## Acceptance Criteria

### AC: score

**Given** every setting combination and known action, **when** scoring, **then** Lean and Starlark agree on every score. Try all pairs including ties and require the earliest maximum. Reject empty menus and unknown move kinds before selecting. Lean scores model only the listed legal kinds. Compare the indexed maximum on four-move menus including two equally valued farms competing with a road and improvements competing with a city or farm. Check real improvement tuples on each pair of distinct tracks. Vary both target levels independently from one to five. Changing only those fields must preserve the earliest winning position.

**Given** any bot settings, **when** the pre-roll menu contains only `wait`, **then** choose index 0. With `timber` appended, choose index 1. In discard-only menus choose the first entry. Prefer walls to waiting and suppress proposals for either new kind. Confirm that at Bold risk a road beats an earlier city improvement.

**Given** any bot settings, **when** a legal `progress-play` or `activate` is offered, **then** choose according to its score, retain first position on a tie and ignore the move payload when scoring. With a dedicated progress menu, take the first choice except when ranking free roads with board information. Reject an empty dedicated menu and reject an unrecognized action in ordinary mode.

**Given** a public position, **when** two sites tie on action score, **then** prefer higher production, fresh resources and roll diversity and account for city commodities. Compare examples against the Lean utility and distance model. Lean covers utility and distance examples. The graph traversal, road suppression and tie ordering are exercised by executable tests. Check the graph search independently with frozen menus, blocked and occupied paths, a dead end before a viable opening road, exhausted reach and newly connected sites. Refuse a pointless paid road at every setting.

### AC: market

**Given** a fresh, valid market projection, **when** Scout negotiates, **then** Lean and Starlark must match the expected complete command at all settings. Use frozen inputs and a 100,000-step script limit. Check rates 2, 3 and 4, missing and disabled kinds, reserve boundaries, competing moves, equal surpluses and no second publication in one turn. Exercise grain and wool with every combination of Iron World and Cities & Knights. Audit Lean proofs for the posting and payment checks, nine-slot lots and projected building costs.

Check mixed commodities, the last card, smaller counteroffers, declined and unanswered invitations, an unaffordable counter, a changed ask and a price equal to the bank. Accept a generous two-for-one offer as a responder and a counter delivering an extra requested card as proposer. With equally priced replies, favor invitation order even if the first invited seat has the higher number.

## Open Questions

How should these parameters change after balance trials?

---
*This document follows the https://specscore.org/feature-specification*
