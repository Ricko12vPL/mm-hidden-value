# mm-hidden-value

A two-player market-making game with a hidden value, Bayesian and fixed-width quoting agents in OCaml, and a check of the Glosten-Milgrom zero-profit spread.

Status: the protocol is frozen, the agents are tuned on development seeds, and the Glosten-Milgrom part is done. The final tournament (sealed agents, sealed deals) has not been run yet, so there is no tournament result below.

## Results so far

### Glosten-Milgrom first trade

A maker who has seen no cards faces one trader: informed with probability alpha (knows V), noise otherwise. The zero-profit spread s* is computed exactly from the deck (PROTOCOL.md section 3). The measured spread comes from 1,000,000 simulated arrivals per alpha, with a batch bootstrap.

| alpha | predicted s* | measured | 95% CI | relative error |
|---|---|---|---|---|
| 0.1 | 1.1868 | 1.2082 | [1.1804, 1.2371] | 1.8% |
| 0.2 | 2.3948 | 2.4148 | [2.3851, 2.4446] | 0.8% |
| 0.3 | 3.6519 | 3.6620 | [3.6319, 3.6927] | 0.3% |
| 0.5 | 6.4576 | 6.4607 | [6.4275, 6.4933] | 0.05% |

All four agree under the pre-registered family rule: each 98.75% interval contains s*. The four measurements share the same arrivals, so their errors are correlated, which is why all four sit slightly above the prediction. This checks that the simulator and the exact calculation agree; it is not an independent test of the theory.

### Glosten-Milgrom over ten rounds (alpha = 0.3)

![Sequential simulation](results/gm_sequential.png)

- **Updating maker:** it updates its posterior after every trade and quotes zero-profit prices. Its spread narrows from 3.65 to 2.24 over ten rounds while its expected profit stays zero.
- **Static maker:** it keeps the round-0 quotes for all ten rounds.
- **Two pre-registered predictions, reported as measured:**
  - **"The updating maker's 95% CI contains 0 in every round" held in 8 of 10 rounds.** An exact enumeration of all 22,132 reachable histories gives expected P&L 0 in every round. The two misses, rounds 3 and 6, are sampling noise.
  - **"The static maker's loss grows over the rounds" was wrong.** With fixed quotes, a fixed V and a fresh trader every round, its expected P&L is the same in every round, and that value is zero. The cost of not updating falls on the noise traders, who keep paying the wide spread. It does not fall on the maker.

### Development (tuning seeds only)

- **Tuning:** B chose width 6, tau 2 and sigma_q 1, and BI added kappa 1 (`results/dev/`). Every chosen value lies on an edge of the pre-registered grid.
- **Pilot:** 2,000 deals fixed the final sample size at N = 50,000.

These numbers are not the result. The final comparisons run once, on sealed deals and against sealed opponents.

## The game

Forty cards, values 1 to 10, four of each. Eight are dealt, and the hidden value V is their sum. Each player sees three cards, and two cards are seen by nobody.

Over ten rounds the players take turns as market maker. The maker posts an integer bid and ask at most 8 apart. The other player buys one at the ask, sells one at the bid, or passes. Positions are limited to +/-5 and settle at V.

Full rules: PROTOCOL.md, section 2.

## Build and test

Needs opam and uv.

```
make setup     # local opam switch and Python env, versions from the lock files
make test      # OCaml expect and QCheck property tests, Python tests
make gm        # Glosten-Milgrom simulations and summary
```

`make coverage` reports OCaml line coverage (bisect_ppx; 96.8% of lib/ at the last run). `make tune` and `make pilot` reproduce the development runs.

## Use of AI

Built with Claude Code. The game rules, the protocol freeze and the project decisions are the author's (NOTES.md). Claude Code drafted the code and documents.

## License

Code: MIT.
