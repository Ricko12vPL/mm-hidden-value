# Notes

Decisions made by the author. Claude Code drafts code and documents; the choices below are the author's.

## Decisions

| Date | Decision | Why |
|---|---|---|
| 2026-12-30 | Game rules as drafted: 40-card deck (values 1-10, four of each), 8 cards dealt, hidden value V = sum of the 8 cards; two players see 3 cards each, 2 cards are seen by nobody; 10 rounds with the market-maker role alternating; the maker posts integer bid and ask with width 1-8; the other player buys 1 at the ask, sells 1 at the bid or passes; position limit +/-5; positions settle at V; every deal is played twice with seats swapped | Simple two-player zero-sum game whose invariants can be checked by property tests; seat swapping cancels card luck in paired comparisons. |
| 2026-12-30 | Create the public repo `Ricko12vPL/mm-hidden-value` now | The protocol commit should be public before any result, as in projects 1 and 2. |

## Environment

- Machine: MacBook Pro, Apple M5 Max, 36 GB unified memory (arm64).
