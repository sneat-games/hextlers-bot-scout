# Scout · a Hextlers bot

One [Starlark script](pack/choose.star) for all levels. Scout ranks legal moves and negotiates trades from a fresh projection of its own hand and visible terms. It has no clock, persistent memory or network. A human can change the [declared settings](pack/manifest.json) before play. The game host owns the timer, selection validation and recheck. Scout counts productive rolls, looks for resources and numbers it lacks, and values commodity production at cities. It plans up to three road pieces ahead, using the public position at decision time. Opponents may still cut off a route before the next turn. Reserved still values attacks. Difficulty labels describe weights and have no measured strength guarantee.

Use Go 1.27.3, the pinned Lean toolchain and Specs Core CLI 0.68.1. Run `bash check.sh` to compare [Lean](pack/Choose.lean) with the script over 675 scores, 432 four-entry menus and 54 dedicated progress menus. Go independently checks 16,875 action pairs against the scores. See [the contract](spec/features/scout/README.md). Contribute policy, proof, examples and revised manifest together in a reviewed change. The [game](https://github.com/sneat-games/hextlers) pins reviewed releases separately. AGPL-3.0-only.

Scout builds a wall in preference to waiting. When discarding, it takes the first legal option, which Standard orders by the number of cards held. Scout rechecks after each card and never proposes a trade during discards.

Scout chases the robber off a tile that should pay it, before it builds. It recruits knights on corners where it does not want to settle, and with Conquestor it moves them into its homes, where they need no grain.

Before rolling, Scout plays Emergency Timber when offered. It scores the card at 9 and keeping it at 1. The host controls eligibility. After the roll the same wait option ends the turn.

In placed matches, Scout can use the public route award to select legal knight moves, settlements and roads. It uses public Cities & Knights context to decide whether to play a progress card and resolves pending choices from the deciding seat's permitted menu. The [card scenarios](progress_test.go) cover each playable card, including a reason to save it, and test required responses and contested route choices. Public Archive and Civic Charter award their points on draw.

Scout scores city improvements and farms at 10 and settlements at 11. When improvements tie for the highest score, it takes the earliest offer regardless of track or level. At Bold risk a road scores 11, so building roads can delay an improvement. With Iron World enabled, the game only offers affordable moves. When Standard supplies public build context and both a settlement and a city upgrade are legal, Scout compares the added production, coverage and risk that a rival will take the settlement site. Scout takes a winning build when it can.

All four winning positions, late ties and setting-dependent selections are exercised. The model proves a two-entry tie. Movement ties with waiting, so menu order matters. Waiting outranks destroying roads.

In a classic game Scout counts its pieces, races for the metropolises, takes 2:1 trades of spare commodities and compares its plans by points per round. It forecasts the time to pay for a build from its homes and the bank. The [classic scenarios](classic_test.go) and the Lean model cover these choices.

## Trading

Scout pack revision 12 opens with a modest offer for the materials a settlement or upgrade needs. After a failed offer it can add a spare card, up to three offers in a turn. It stops after a successful exchange, when the next offer would spend too much, or when the bank can match the price. It preserves materials needed for a build and prefers to spend common wool. Scarcity, a useful port, and grain's extra value in Guilds & Knights can change which cards it offers.

Scout restricts trading with advanced leaders and declines trades with anyone one point from victory. It can make an exception on its own turn when a trade immediately funds a build that gives it a sole win. For other offers with comparable prices, it prefers players who cannot take its reachable settlement sites, then those with fewer victory points. As a responder it protects funded builds, weighs discard risk, and can counter with different terms. Older hosts and bank-only play retain the original reserve and one-card bank purchases.

The [market tests](trade_test.go) compare 168 legacy examples with Lean across all 27 Scout settings. The [public market and build tests](public_test.go) cover offers, replies, bank rates, settlement rivals, resource coverage and a 100,000-step decision budget. Lean models price and reserve properties, and Go compares the new price rule with the executable pack. The host enforces consent, legality, time limits and the one-second decision interval.
