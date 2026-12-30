# mm-hidden-value

In a hidden-value market-making game, a Bayesian quoter beat a fixed-width quoter by 16.3 points per deal [95% CI 16.1, 16.5], and by 11.2 [11.0, 11.3] against seven opponents it never saw during tuning. It still lost to a simple "sniper" that quotes wide and trades only with a 2-point edge (-3.7 [-3.8, -3.7]).

Everything here is a simulation of a game designed for this project. The final tournament ran once: 50,000 sealed deals per pair, 55 pairs, 11 agents. Units are card points; a deal is two games with the seats swapped.

## Results

### Pre-registered comparisons (final tournament, Holm-corrected over the four)

| # | Comparison | Mean P&L per deal | 95% CI | Holm p | Claimed |
|---|---|---|---|---|---|
| H1 (primary) | B (Bayesian) vs F (fixed width) | +16.33 | [16.12, 16.55] | < 1e-300 | yes |
| H2 | B vs S (sniper) | -3.72 | [-3.77, -3.66] | < 1e-300 | yes, B loses |
| H3 | BI (Bayesian with inventory skew) vs B | +5.63 | [5.56, 5.70] | < 1e-300 | yes |
| H4 | B minus F, averaged over sealed opponents T1-T7 | +11.17 | [11.00, 11.34] | < 1e-300 | yes |

A difference is claimed only if the Holm-adjusted p < 0.05 and the 95% bootstrap CI (10,000 resamples of deals) excludes 0. The full report has all 55 pairs with CIs and the SHA-256 of the per-deal file: [results/report.md](results/report.md).

How to read it:
- **H1 is head-to-head against an opponent seen in tuning.** B's parameters were chosen against F and S on separate tuning deals, so H1 shows the gain on fresh deals, not generalisation. That is H4's job.
- **H4: B beats F against 6 of the 7 unseen opponents.** The exception is T7, a bluffer that quotes the mirror image of its information for four rounds. Against T7, F earns 15.8 per deal and B only 2.9. B believes what the bluffer's quotes suggest, and that belief is what the bluffer exploits.
- **H2 is a negative result for the Bayesian quoter.** S was not tuned at all; it uses the same posterior as B but quotes the widest market allowed and trades only when its edge exceeds 2 points. In the descriptive ranking below, the two snipers with the highest thresholds come first.
- **H3: skewing quotes against the position helps,** by +5.6 per deal over plain B.

Ranking (descriptive, not pre-registered; mean P&L per deal over all ten opponents):

| Rank | Agent | Mean |
|---|---|---|
| 1 | T4: sniper, edge 4 (sealed) | +10.00 |
| 2 | S: sniper, edge 2 | +9.39 |
| 3 | T3: sniper, edge 1 (sealed) | +8.35 |
| 4 | BI: Bayesian, inventory skew | +8.27 |
| 5 | B: Bayesian | +5.89 |
| 6 | T5: poorly specified Bayesian (sealed) | +1.79 |
| 7 | T2: fixed, width 7 (sealed) | -3.86 |
| 8 | F: fixed, width 4 | -7.74 |
| 9 | T6: fixed, biased +2 (sealed) | -9.16 |
| 10 | T7: bluffer (sealed) | -10.62 |
| 11 | T1: fixed, width 2 (sealed) | -12.31 |

### Where the loss comes from: adverse selection in one game

Every quote is a free option for the other player. One deal, played by the code (expect test "worked example" in `test/agent_tests.ml`):
- **The hands:** F holds 1, 2, 3, so its own-card estimate is m0 = 34.9. B holds 10, 10, 9. The two hidden cards are 7 and 7, so V = 49.
- **The trades:**

| Round | Maker | Quote | Response |
|---|---|---|---|
| 0 | F | 33/37 | B buys |
| 1 | B | 44/50 | F sells |
| 2 | F | 33/37 | B buys |
| 3 | B | 43/49 | F sells |
| 4 | F | 33/37 | B buys |
| 5-9 | both | unchanged | blocked by the position limit |

- **The result:** F ends short 5 units at an average of 39.6, which settle at 49, a loss of 47.

**F never learns.** It keeps quoting around 34.9 and sells into B's bid because 44 looks rich to it.

**B learns from F's first quote.** A midpoint of 35 says F's hand is weak. Since F's cards are part of V, B lowers its estimate from 54.8 to about 47 and quotes around that. It still buys everything F offers below it.

The trades F gets are exactly the ones that are bad for it: the Glosten-Milgrom point, in a two-player game.

### Glosten-Milgrom check (two-type version)

A maker who has seen no cards faces one trader. The trader is informed with probability alpha (knows V) and noise otherwise. The zero-profit spread s* is computed exactly from the deck; the measured spread comes from 1,000,000 simulated arrivals per alpha.

| alpha | predicted s* | measured | 95% CI | relative error |
|---|---|---|---|---|
| 0.1 | 1.1868 | 1.2082 | [1.1804, 1.2371] | 1.8% |
| 0.2 | 2.3948 | 2.4148 | [2.3851, 2.4446] | 0.8% |
| 0.3 | 3.6519 | 3.6620 | [3.6319, 3.6927] | 0.3% |
| 0.5 | 6.4576 | 6.4607 | [6.4275, 6.4933] | 0.05% |

All four agree under the pre-registered family rule: each 98.75% interval contains s*. The four measurements share the same arrivals, so their errors are correlated. This checks the simulator against the exact calculation; it is not an independent test of the theory.

Over ten rounds (alpha = 0.3), a maker who updates its posterior after every trade narrows its spread from 3.65 to 2.24 at zero expected profit.

![Sequential simulation](results/gm_sequential.png)

Two pre-registered predictions are reported as measured:
- **"The updating maker's 95% CI contains 0 in every round" held in 8 of 10 rounds.** Exact enumeration of all 22,132 reachable histories gives expected P&L 0 in every round, so the two misses are sampling noise.
- **"The static maker's loss grows over rounds" was wrong.** With fixed quotes, a fixed V and a fresh trader every round, the expected P&L is zero in every round. The cost of not updating falls on the noise traders, who keep paying the wide spread.

## Reproduce

Needs opam and uv. The final tournament took 47 minutes on an Apple M5 Max (CPU, 16 OCaml domains); the report takes about a minute.

```
make setup                  # local opam switch and Python env from the lock files
make test                   # OCaml expect + QCheck property tests, Python tests
UNSEAL=1 make tournament    # once; refuses to overwrite runs/tournament.csv
make report                 # results/report.md and report.json
```

`make tune`, `make pilot` and `make gm` reproduce the development runs and the Glosten-Milgrom part. `make coverage` reports OCaml line coverage (bisect_ppx, 96.8% of `lib/`); Python coverage is 97%.

## Method

**The game.** Forty cards, values 1 to 10, four of each. Eight are dealt, and the hidden value V is their sum.
- Each player sees three cards; two cards are seen by nobody.
- Over ten rounds the players take turns as market maker. The maker posts an integer bid and ask at most 8 apart, and the other player buys one, sells one or passes.
- Positions are limited to +/-5 and settle at V.
- Every deal is played twice with seats swapped, so card luck cancels within a deal, and all pairs play the same deals.

The engine is in OCaml with integer prices. Property tests (QCheck) check:
- zero sum;
- exact settlement when the trades are replayed;
- the position limit;
- that an agent's views do not change when every card it cannot see is changed.

**The agents** (PROTOCOL.md section 4). F quotes a fixed width around its own-card estimate. B, BI and S keep an exact posterior over the opponent's hand sum, using the opponent's quote midpoints and its responses to their own quotes. The seven sealed agents T1-T7 were fixed in the protocol before any game and were not played until the final run.

**Order of work.**
1. Protocol committed and frozen.
2. Tuning on seeds 0-19,999.
3. Pilot on seeds 500,000-501,999, which set N = 50,000.
4. Report code rehearsed on the pilot deals.
5. One final run on seeds from 1,000,000,000, with `UNSEAL=1`.

Every change after the freeze is a dated entry in PROTOCOL.md section 9.

## Limitations

- **It is a game I designed, not a market.** Two players, one unit per trade, a public history and agents written by hand. The numbers say nothing about real markets.
- **The tuned values sit on the edge of the pre-registered grid** (width 6, tau 2, sigma_q 1, kappa 1). A wider grid might have given B more, perhaps enough to change H2. The grid was not extended after seeing this.
- **H1 is against an opponent B was tuned against.** Only H4 measures generalisation, and seven sealed opponents are a small, hand-picked set.
- **The p-values are extreme because N is large and the game is deterministic given the deal.** The effect sizes and intervals are the informative part.
- **The ranking table is descriptive** and was not pre-registered.
- **The Glosten-Milgrom agreement checks the simulator against the exact calculation** of the same model.

## Use of AI

Built with Claude Code. The game rules, the protocol freeze, the decision to run the final tournament and the other project decisions are the author's (NOTES.md). Claude Code drafted the code and documents.

## License

Code: MIT.
