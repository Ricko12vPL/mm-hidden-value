# Tournament report: `results/dev/pilot.csv`

SHA-256 of the per-deal file: `5247333acc7d2a52e9975f59f0d64cdb30578a4a5ad6144503e0cda3652f9115`

## Pre-registered comparisons (Holm-corrected)

| Comparison | Deals | Mean P&L per deal | 95% CI | p | Holm p | Claimed |
|---|---|---|---|---|---|---|
| H1 B vs F | 2000 | 16.409 | [15.347, 17.468] | 4.2e-168 | 8.4e-168 | yes |
| H2 B vs S | 2000 | -3.796 | [-4.059, -3.538] | 1.3e-150 | 1.3e-150 | yes |
| H3 BI vs B | 2000 | 5.881 | [5.533, 6.242] | 7.7e-188 | 2.3e-187 | yes |

Claimed: Holm p < 0.05 and the 95% CI excludes 0.

## All pairs (mean P&L per deal of the agent, seats swapped)

| Agent | Opponent | Deals | Trades | Mean | 95% CI |
|---|---|---|---|---|---|
| F | B | 2000 | 15255 | -16.409 | [-17.468, -15.347] |
| F | BI | 2000 | 15038 | -17.545 | [-18.646, -16.457] |
| F | S | 2000 | 10877 | -17.343 | [-18.282, -16.421] |
| B | BI | 2000 | 12755 | -5.881 | [-6.242, -5.533] |
| B | S | 2000 | 7562 | -3.796 | [-4.059, -3.538] |
| BI | S | 2000 | 8048 | -1.389 | [-1.645, -1.131] |

## Ranking (descriptive, not pre-registered)

Mean P&L per deal averaged over all opponents. No test or CI is attached.

| Rank | Agent | Mean over opponents |
|---|---|---|
| 1 | S | 7.509 |
| 2 | BI | 7.346 |
| 3 | B | 2.244 |
| 4 | F | -17.099 |
