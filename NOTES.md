# Notes

Decisions made by the author. Claude Code drafts code and documents; the choices below are the author's.

## Decisions

| Date | Decision | Why |
|---|---|---|
| 2026-12-30 | Game rules as drafted: 40-card deck (values 1-10, four of each), 8 cards dealt, hidden value V = sum of the 8 cards; two players see 3 cards each, 2 cards are seen by nobody; 10 rounds with the market-maker role alternating; the maker posts integer bid and ask with width 1-8; the other player buys 1 at the ask, sells 1 at the bid or passes; position limit +/-5; positions settle at V; every deal is played twice with seats swapped | Simple two-player zero-sum game whose invariants can be checked by property tests; seat swapping cancels card luck in paired comparisons. |
| 2026-12-30 | Create the public repo `Ricko12vPL/mm-hidden-value` now | The protocol commit should be public before any result, as in projects 1 and 2. |
| 2026-12-30 | Freeze PROTOCOL.md as of commit `1210b9e` (sections 1-9); later changes only as dated entries in section 9 | Accepted the drafted agents, sealed set, seeds and comparisons ("zamrażam protokół") before any agent or simulation ran. |
| 2026-12-30 | Measure OCaml test coverage with bisect_ppx | Keep the 80% coverage rule visible for the OCaml code too. |
| 2026-12-30 | Run the final tournament now (UNSEAL=1, N = 50,000, sealed agents T1-T7), once, after commit `7f28ec5`, and write the report | Development work and the report rehearsal are done; asked for the single final run. |

## Environment

- Machine: MacBook Pro, Apple M5 Max, 36 GB unified memory (arm64).
- bisect_ppx: the released 2.8.3 needs ppxlib < 0.36, which does not build on OCaml 5.4. Pinned instead to commit `7061d643ff492b0045796357ee6917ded21fb1f0` of open pull request aantron/bisect_ppx#448 ("Support ppxlib.0.36.0"). It is a test-time tool only and does not touch any result.
