"""Command line: `python -m mm_analysis.cli (gm | pilot | final)`."""

import argparse
import csv
import json
from dataclasses import asdict
from pathlib import Path

import numpy as np

from mm_analysis import gm, stats, tournament

RESULTS = Path("results")
RUNS = Path("runs")


def run_gm() -> None:
    counts = gm.load_counts(RUNS / "gm_first_trade_counts.csv")
    first = [gm.first_trade(a, counts[a]) for a in sorted(counts)]
    with (RESULTS / "gm_first_trade.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(
            [
                "alpha",
                "predicted",
                "measured",
                "ci95_lo",
                "ci95_hi",
                "ci9875_lo",
                "ci9875_hi",
                "relative_error",
                "agrees",
            ]
        )
        for r in first:
            w.writerow(
                [
                    r.alpha,
                    f"{r.predicted:.4f}",
                    f"{r.measured:.4f}",
                    f"{r.ci95[0]:.4f}",
                    f"{r.ci95[1]:.4f}",
                    f"{r.ci_family[0]:.4f}",
                    f"{r.ci_family[1]:.4f}",
                    f"{r.relative_error:.4f}",
                    r.agrees,
                ]
            )
    seq = gm.sequential(RUNS / "gm_sequential_batches.csv")
    with (RESULTS / "gm_sequential.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["maker", "round", "mean_pnl", "ci95_lo", "ci95_hi", "mean_spread"])
        for s in seq:
            w.writerow(
                [
                    s.maker,
                    s.round,
                    f"{s.mean_pnl:.5f}",
                    f"{s.ci95[0]:.5f}",
                    f"{s.ci95[1]:.5f}",
                    f"{s.mean_spread:.4f}",
                ]
            )
    print((RESULTS / "gm_first_trade.csv").read_text())
    print((RESULTS / "gm_sequential.csv").read_text())


def run_pilot() -> None:
    table = tournament.load(RESULTS / "dev" / "pilot.csv")
    h1 = tournament.values(table, "B", "F")
    sd = float(np.std(h1, ddof=1))
    n = stats.sample_size(sd)
    summary = {"pilot_deals": len(h1), "h1_mean": float(h1.mean()), "h1_sd": sd, "N": n}
    (RESULTS / "dev" / "pilot_summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


def run_final() -> None:
    table = tournament.load(RESULTS / "tournament.csv")
    comparisons = stats.compare(tournament.hypotheses(table))
    out = [asdict(c) | {"claimed": c.claimed} for c in comparisons]
    (RESULTS / "report.json").write_text(json.dumps(out, indent=2) + "\n")
    print(json.dumps(out, indent=2))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("step", choices=["gm", "pilot", "final"])
    step = parser.parse_args().step
    {"gm": run_gm, "pilot": run_pilot, "final": run_final}[step]()


if __name__ == "__main__":
    main()
