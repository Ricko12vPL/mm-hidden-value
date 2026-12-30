# Protocol

Date: 2026-12-30. Toolchain: OCaml 5.4.1, dune 3.25.0, Core v0.17.2, ppx_expect v0.17.3, QCheck 0.91 (pinned in `dune-project`).

Written and committed before any tournament game, simulated P&L or measured spread exists. A change after that point is recorded in section 9 as a dated deviation and does not replace the original text.

## 1. Question

1. In a two-player market-making game with a hidden value, does a Bayesian quoter that learns from the other player's quotes and trades earn more per deal than a fixed-width quoter that only uses its own cards?
2. In the two-type version of the game, does the simulated break-even spread match the Glosten-Milgrom zero-profit spread computed exactly from the deck?

## 2. The game

The rules are the author's decision of 2026-12-30 (NOTES.md). The game is original; it is not a copy of any published game.

- Deck: 40 cards, values 1 to 10, four of each. A deal is 8 cards drawn without replacement. The hidden value V is the sum of the 8 cards. E[V] = 44, Var[V] = 54.15 (exact, `test/expect_tests.ml`), range 12 to 76.
- Seat 0 sees cards 1-3, seat 1 sees cards 4-6, cards 7-8 are seen by nobody.
- 10 rounds. The maker role alternates. The maker posts an integer bid and ask with width 1 to 8. The other player buys one unit at the ask, sells one unit at the bid, or passes. A trade that would take either position beyond +/-5 is not executed. All quotes and responses are public.
- At the end, P&L = cash + position x V. The game is zero-sum. Prices and cash are integers, so settlement is exact.
- Every deal is played twice with seats swapped: agent A holds hand 0 and makes first, then A holds hand 1 and B makes first. The unit of analysis is the deal: A's P&L summed over both games.
- Deals come from `Deck.deal_of_seed seed`, one random stream per deal. All agents are deterministic functions of what they see, so every pair of agents plays exactly the same deals and the same seat assignments.

Engine invariants, checked by property tests (`test/properties.ml`, QCheck) on every CI run: positions, cash and P&L sum to zero; replaying the executed trades reproduces cash and positions, never breaches the limit, and settles exactly at V; a deal is 8 cards of the deck; an agent's views do not change when every card it cannot see is changed; swapping the two agents negates the swapped-seat score.

## 3. Glosten-Milgrom prediction (computed before any simulation)

Two-type version: a market maker who has seen no cards faces one trader per round. With probability alpha the trader is informed: knows V, buys if V > ask, sells if V < bid, otherwise passes. With probability 1 - alpha the trader is noise: buys or sells with probability 1/2 each. The zero-profit quotes satisfy

- ask = E[V | trader buys at ask], with P(buy | V) = alpha 1[V > ask] + (1 - alpha)/2,
- bid = E[V | trader sells at bid], with P(sell | V) = alpha 1[V < bid] + (1 - alpha)/2.

This is the Glosten-Milgrom (1985) zero-profit condition for the first trade. In the binary textbook case (V_L or V_H with probability 1/2) it gives spread = alpha (V_H - V_L), the standard textbook result (e.g. Hasbrouck, Empirical Market Microstructure, 2007); `test/expect_tests.ml` checks that the solver reproduces this (alpha 0.1, 0.3, 0.5 on V in {0, 100}: spreads 10, 30, 50).

For this deck, V has the exact distribution of a sum of 8 cards (enumerated in `Gm.deal_distribution`, total probability 1). The fixed points are found by bisection (`Gm.break_even_ask`, `Gm.break_even_bid`). Output of `dune exec ./bin/main.exe -- predict`:

| alpha | ask | bid | predicted spread s* |
|---|---|---|---|
| 0.10 | 44.5934 | 43.4066 | 1.1868 |
| 0.20 | 45.1974 | 42.8026 | 2.3948 |
| 0.30 | 45.8260 | 42.1740 | 3.6519 |
| 0.50 | 47.2288 | 40.7712 | 6.4576 |

### Measurement

- For each alpha above, simulate n = 1,000,000 trader arrivals. Arrival i draws a deal from seed 2,000,000,000 + i (its V), a trader type and a noise direction from its own stream. The same arrivals are used for every half-spread (common random numbers).
- The maker quotes ask = 44 + h, bid = 44 - h for h on the grid 0.00, 0.01, ..., 5.00. Mean maker P&L per arrival is computed for each h.
- Measured break-even spread s_m = 2 h_m, where h_m is the first grid crossing of mean P&L from negative to non-negative, linearly interpolated between the two grid points.
- 95% CI for s_m: the arrivals are split into 1,000 consecutive batches of 1,000; batches are resampled with replacement 2,000 times (seed 0), and s_m is recomputed for each resample; percentile interval.
- Agreement for an alpha: the 95% CI of s_m contains s*. Reported: s_m, its CI, and the relative error |s_m - s*| / s*. The CV line uses the largest relative error over the four alphas.

This measurement checks that the simulator and the exact calculation agree; it is not an independent test of the theory, and the README says so.

### Secondary, descriptive: sequential trading

With alpha = 0.3, a maker who updates a posterior over V after every response and quotes the zero-profit ask and bid for that posterior (P(pass | V) = alpha 1[bid <= V <= ask]) is compared with a maker who keeps the first-round quotes for all 10 rounds. 200,000 games, seeds 3,000,000,000 + i. Prediction: the updating maker's mean P&L per round is zero in every round (the 95% CI contains 0), and its spread narrows over rounds; the static maker's loss per round grows as rounds pass. Reported as a table and figure, not as a claim.

## 4. Agents

All agents quote integer prices: bid = round(center - width/2), ask = bid + width. As takers, they buy if their estimate of V minus the ask exceeds their edge, sell if the bid minus their estimate exceeds their edge, and otherwise pass. Width and edge values are in price units (card points).

Shared quantities, for a player holding cards c with sum c_s:
- m0 = c_s + 5 (220 - c_s) / 37: E[V] from own cards only.
- Opponent hand sum S: the 3 opponent cards are a draw from the 37 cards not in own hand. Prior weight of S = number of 3-card subsets of those 37 cards with sum S.
- E[V | c, S] = c_s + S + 2 (220 - c_s - S) / 34.

Development agents (tuned only on development seeds, section 5):

| Name | Quotes | As taker | Parameters |
|---|---|---|---|
| F (fixed) | center m0, width 4, never updates | edge 0 around m0 | none tuned |
| B (Bayesian) | center = posterior mean of V | edge 0 around posterior mean | width w, tau, sigma_q |
| BI (Bayesian with inventory) | center = posterior mean - kappa x own position | as B | B's tuned w, tau, sigma_q; kappa |
| S (sniper) | width 8 around posterior mean | edge theta = 2 around posterior mean | none tuned |

Posterior of B, BI and S: over S, the opponent's hand sum. The opponent's own estimate is modelled as m(S) = S + 5 (220 - S) / 37. Likelihood of each public event:
- the opponent quoted (b, a) as maker: Normal density of the midpoint (a + b)/2 around m(S) with standard deviation sigma_q;
- the opponent responded to our quote (b, a): P(buy) = logistic((m(S) - a) / tau), P(sell) = logistic((b - m(S)) / tau), P(pass) = 1 - P(buy) - P(sell). A response blocked by the position limit still counts as observed.
Posterior mean of V = sum over S of posterior(S) x E[V | c, S]. S uses tau = 1, sigma_q = 2.

Tuning grid (development seeds only): w in {2, 4, 6}, tau in {0.5, 1, 2}, sigma_q in {1, 2, 4}; then kappa in {0.25, 0.5, 1} with the chosen B parameters. Selection rule: the highest mean P&L per deal against the pool {F, S} over development tuning seeds 0 to 19,999; ties go to the smaller width, then the smaller tau, sigma_q, kappa.

Sealed agents: parameters fixed here and not run until the final tournament (section 6). They are not used for tuning and are not looked at before then.

| Name | Behaviour |
|---|---|
| T1 | F with width 2 |
| T2 | F with width 7 |
| T3 | S with theta = 1 |
| T4 | S with theta = 4 |
| T5 | B with width 3, tau = 4, sigma_q = 8 (a poorly specified learner) |
| T6 | F with center m0 + 2 (biased upward) |
| T7 | Bluffer: in rounds 0-3 quotes width 4 around 88 - m0 (the mirror image of its information) and passes as taker; from round 4 on behaves as F |

## 5. Seeds

| Use | Deal seeds |
|---|---|
| Tuning | 0 to 19,999 |
| Pilot for the sample size | 500,000 to 501,999 |
| Final tournament | 1,000,000,000 + i, i = 0 to N - 1 |
| Glosten-Milgrom first trade | 2,000,000,000 + i |
| Glosten-Milgrom sequential | 3,000,000,000 + i |

Code that plays final-tournament seeds or sealed agents refuses to run unless the environment variable `UNSEAL=1` is set. It is set once, for the final tournament, on the author's explicit request.

## 6. Final tournament and comparisons

All agents (F, B, BI, S and T1-T7) play a round robin on the same N final deals. The table reports, for every pair, the mean P&L per deal of the row agent with a 95% CI.

Pre-registered comparisons, one family, Holm-corrected:

| # | Comparison | Per-deal value |
|---|---|---|
| H1 (primary) | B vs F | B's swapped-seat P&L against F |
| H2 | B vs S | B's swapped-seat P&L against S |
| H3 | BI vs B | BI's swapped-seat P&L against B |
| H4 | B vs F against unseen opponents | mean over T1-T7 of [B's P&L against T_k minus F's P&L against T_k] on the same deal |

- Deals are independent by construction, so the bootstrap resamples deals (not blocks): 10,000 resamples, seed 0, percentile 95% CI of the mean.
- p-value: two-sided one-sample t-test of the mean per-deal value against 0 (N is at least 10,000).
- Claim rule: a difference is claimed only if the Holm-adjusted p < 0.05 and the 95% CI excludes 0. Otherwise the README says the difference was not shown.
- A pair in which no trade is executed in any deal is reported as "no trades" and has no CI.

Sample size: before the final tournament, B, F and the tuned agents play the 2,000 pilot deals. N is the smallest of 10,000, 20,000, 50,000 and 100,000 for which 1.96 sd / sqrt(N) <= 0.25 for H1, where sd is the pilot standard deviation of H1's per-deal value; if none qualifies, N = 100,000. N is written into section 9 before the final run.

## 7. Outputs

- `results/tournament.csv` (per pair, per deal), `results/gm_first_trade.csv`, `results/gm_sequential.csv`.
- `results/report.md` and `results/report.json` from the Python analysis.
- The README states the result as measured in this simulation only.

## 8. Not in scope

Reinforcement learning, equilibrium of the game, more than two players, real market data.

## 9. Deviations and additions

### 2026-12-30, after the protocol commit and before any agent, simulation or result

1. **Glosten-Milgrom agreement over four alphas.** With four separate 95% intervals, a correct simulator misses at least one about 19% of the time. The per-alpha 95% intervals are still reported, but the overall statement "the simulation agrees with the prediction" requires each alpha's 98.75% interval (1 - 0.05/4, Bonferroni) to contain s*. A miss under that rule is reported as a disagreement and investigated as a possible simulator bug; it is not removed.
2. **Sealed agents and testing.** T1-T7 are written on day 2 with the other agents. Unit tests may call them on hand-made views (not deals from any seed range in section 5) to check that their quotes are valid. They play no game on any seed before the final tournament. If any agent raises an error during the final tournament, the run stops, the fix is recorded here, the whole final tournament is rerun on the same seeds for every pair, and the README reports the failure.
3. **Rounding of quotes.** bid = floor(center - width/2 + 0.5), that is, halves round up; ask = bid + width.
4. **Sniper as maker.** PROJECTS.md describes a sniper that only hits quotes. In this game every player must quote when it is the maker, so S quotes the widest market the rules allow (width 8) around its posterior mean.
5. **What H1 shows.** B's parameters are tuned against the pool {F, S} on tuning seeds, so H1 (B vs F) is a head-to-head result on fresh deals against an opponent seen during tuning, not a generalisation result. H4 (against the sealed T1-T7) is the generalisation test. The README and the CV line say this.
6. **Pinning.** All transitive opam packages are pinned in `mm_hidden_value.opam.locked` (generated by `opam lock`), used by `make setup` and CI.
7. **Citation.** The textbook reference in section 3 no longer gives a chapter number, which had not been checked against the book.

### 2026-12-30, with the agent code and before any tuning or simulation run

8. **T6.** "F with center m0 + 2" is implemented with the shifted estimate used both for quoting and as taker (the agent believes V is 2 higher), so it is a biased F, not an F that only skews its quotes.
9. **Degenerate posterior in the sequential simulation.** After two passes in a row the updating maker's posterior can put all its mass on one value (V = 44). The zero-profit ask and bid are then both that value; the solver returns it instead of failing.
10. **Coverage.** OCaml line coverage is measured with bisect_ppx (`make coverage`); it is a code-quality figure, not a result.

### 2026-12-30, after tuning, the pilot and the Glosten-Milgrom simulations; before any final-tournament deal

11. **Tuning result** (`results/dev/tuning_b.csv`, `tuning_bi.csv`, selection in `results/dev/selected.txt`): B uses width 6, tau 2, sigma_q 1; BI adds kappa 1. Each chosen value lies at an edge of its pre-registered grid; the grid is not extended, and the README lists this as a limitation.
12. **N.** Pilot (2,000 deals, seeds 500,000 to 501,999): H1 per-deal standard deviation 24.06. 1.96 x 24.06 / sqrt(20,000) = 0.333 > 0.25 and 1.96 x 24.06 / sqrt(50,000) = 0.211 <= 0.25, so **N = 50,000** final deals (seeds 1,000,000,000 to 1,000,049,999).
13. **Sequential simulation fixes.** The first two runs of `gm-sequential` stopped with an error before writing any output: (a) the quote tree also expanded responses of probability zero (a pass when no value in the support lies between bid and ask), which divided by zero; such branches are now skipped, since they never occur; (b) at the mean of a one-point posterior the gap came out as -7e-15 instead of 0; the solver now treats |gap| <= 1e-9 at an end of the interval as zero. Neither change affects the first-trade simulation or the predicted spreads in section 3, which the tests still reproduce.

### 2026-12-30, after the Glosten-Milgrom results; before any final-tournament deal

14. **Sequential predictions, as measured (not changed after the fact).** Section 3 predicted that the updating maker's 95% CI contains 0 in every round: it does in 8 of 10 rounds; rounds 3 (-0.039 [-0.067, -0.010]) and 6 (0.032 [0.007, 0.057]) miss, in opposite directions. Section 3 also predicted that the static maker's loss per round grows: it does not; its mean P&L stays within about 0.04 of 0 in every round. That prediction was wrong in theory: with fixed quotes, V fixed and a fresh trader each round, the static maker's unconditional expected P&L is the same in every round, its round-0 value, which is zero. An exact test added afterwards (`test/gm_sim_tests.ml`, all 22,132 reachable histories, no sampling) gives expected P&L 0 (|x| < 1e-13) for the updating maker at every node and for the static maker in every round, so the two missing rounds are sampling noise (the static maker deviates the same way in both, on the same trader draws). What updating changes is the spread: 3.65 in round 0 to 2.24 in round 9, at zero expected profit.
15. **Final-tournament output and N in code.** N = 50,000 is a constant in `lib/tournament.ml`; `make tournament` takes no N and refuses to run if `runs/tournament.csv` exists. The per-deal file (about 46 MB, estimated from the pilot at 17 bytes per row) is written to `runs/` and not committed; it is reproducible because all agents are deterministic, and its SHA-256 is recorded in `results/report.md` and `report.json`. Section 7's `results/tournament.csv` is replaced by this.
16. **Report rehearsal.** The report code (`analysis/mm_analysis/report.py`: H1-H4 with Holm, every pair with a CI, "no trades" pairs without one) was run on the pilot deals (development seeds, H1-H3 only, `results/dev/rehearsal/`) before unsealing.

### 2026-12-30, after the final tournament (run once, on the author's request, NOTES.md)

17. **Presentation changes after the final run; no comparison, threshold or data changed.** p-values below the smallest double now print as "< 1e-300" instead of 0; a ranking of agents by mean P&L over all opponents was added to the report, labelled descriptive and not pre-registered; the README's worked example of adverse selection is a real game reproduced by an expect test. The final run took 47 minutes; per-deal file SHA-256 `d54cab364a871edc34dc46c8830447be101a9f15d246f4c2d25d1ada183e0151`.

