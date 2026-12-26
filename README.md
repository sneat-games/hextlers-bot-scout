# Scout · a Hextlers bot

One [Starlark script](pack/choose.star) for all levels. Scout selects the first highest-scoring legal move. It has no clock, private state or network. A human can change the [declared settings](pack/manifest.json) before play. The game host owns the timer, selection validation and recheck. This first strategy does no lookahead. It may miss tactical opportunities or prefer a new road over saving for a city.

Use Go 1.27.3, the pinned Lean toolchain and Specs Core CLI 0.68.1. Run `bash check.sh` to compare [Lean](pack/Choose.lean) with the script over 351 scores and 4,563 action pairs. See [the contract](spec/features/scout/README.md). Contribute policy, proof, examples and revised manifest together in a reviewed change. The [game](https://github.com/sneat-games/hextlers) pins reviewed releases separately. AGPL-3.0-only.
