# Scout · a Hextlers bot

One [Starlark script](pack/choose.star) for all levels. Scout ranks legal moves and negotiates trades from a fresh projection of its own hand and visible terms. It has no clock, persistent memory or network. A human can change the [declared settings](pack/manifest.json) before play. The game host owns the timer, selection validation and recheck. Scout counts productive rolls, looks for resources and numbers it lacks, and values commodity production at cities. It plans up to three road pieces ahead, using the public position at decision time. Opponents may still cut off a route before the next turn. Reserved still values attacks. Difficulty labels describe weights and have no measured strength guarantee.

Use Go 1.27.3, the pinned Lean toolchain and Specs Core CLI 0.68.1. Run `bash check.sh` to compare [Lean](pack/Choose.lean) with the script over 540 scores, 324 four-entry menus and 54 dedicated progress menus. Go independently checks 10,800 action pairs against the scores. See [the contract](spec/features/scout/README.md). Contribute policy, proof, examples and revised manifest together in a reviewed change. The [game](https://github.com/sneat-games/hextlers) pins reviewed releases separately. AGPL-3.0-only.

Scout builds a wall in preference to waiting. When discarding, it takes the first legal option, which Standard orders by the number of cards held. Scout rechecks after each card and never proposes a trade during discards.

Before rolling, Scout plays Emergency Timber when offered. It scores the card at 9 and keeping it at 1. The host controls eligibility. After the roll the same wait option ends the turn.

Scout revision 9 scores legal progress card plays at 8 and activating a knight the same as promoting one. When the game asks Scout to resolve a dedicated progress choice, it takes the provider's first legal option from its own menu except when ranking free roads with a public board.

Scout scores city improvements and farms at 10 and settlements at 11. When improvements tie for the highest score, it takes the earliest offer regardless of track or level. At Bold risk a road scores 11, so building roads can delay an improvement. With Iron World enabled, the game only offers affordable moves. When Standard supplies public build context and both a settlement and a city upgrade are legal, Scout compares the added production, coverage and risk that a rival will take the settlement site. Scout takes a winning build when it can.

All four winning positions, late ties and setting-dependent selections are exercised. The model proves a two-entry tie. Movement ties with waiting, so menu order matters. Waiting outranks destroying roads.

## Trading

Scout pack revision 11 can offer mixed baskets of ordinary resources. It looks for a legal settlement or upgrade that is one to three cards short, reserves that build's materials, and offers spare cards for the shortage. Public hand sizes influence price. Scout asks for more from a player with a bigger hand and offers more when its own hand is bigger. It can use the bank at the public rate, including port discounts.

Scout compares concrete replies by how well they fund its plan and what they cost. At the same price it prefers a player who cannot take one of its reachable settlement sites, then a player with fewer victory points. It avoids helping a player who could win with the exchanged cards unless Scout can win on its own turn. When responding, it protects already funded builds, weighs the discard threshold, and may counter with a smaller exchange. Older hosts and bank-only play retain the original reserve and one-card bank purchases.

The [market tests](trade_test.go) compare 165 legacy examples with Lean across all 27 Scout settings. The [public market and build tests](public_test.go) cover offers, replies, bank rates, settlement rivals, resource coverage and a 100,000-step decision budget. Lean models price and reserve properties, and Go compares the new price rule with the executable pack. The host enforces consent, legality, time limits and the one-second decision interval.
