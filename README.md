# mm-hidden-value

A two-player market-making game with a hidden value, Bayesian and fixed-width quoting agents in OCaml, and a check of the Glosten-Milgrom zero-profit spread.

Status: in progress. The rules and the engine are done and tested; [PROTOCOL.md](PROTOCOL.md) fixes the prediction, the agents, the seeds and the comparisons before any tournament result. No result yet.

## The game

Forty cards, values 1 to 10, four of each. Eight are dealt; the hidden value V is their sum. Each player sees three cards, two cards are seen by nobody. Over ten rounds the players take turns as market maker: the maker posts an integer bid and ask at most 8 apart, the other player buys one at the ask, sells one at the bid, or passes. Positions are limited to +/-5 and settle at V. Full rules: PROTOCOL.md, section 2.

## Build and test

Needs opam.

```
make setup     # local opam switch with pinned versions
make test      # expect tests and QCheck property tests
make predict   # Glosten-Milgrom zero-profit quotes for this deck
```

## Use of AI

Built with Claude Code. The game rules and project decisions are the author's (NOTES.md); Claude Code drafted the code and documents.

## License

MIT (code).
