"""Command line: `python -m mm_analysis.cli (gm | pilot | final)`."""

import argparse
import csv
import json
from pathlib import Path

import numpy as np

from mm_analysis import figures, gm, report, stats, tournament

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
    figures.sequential(seq, RESULTS / "gm_sequential.png")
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
    """Report on the final tournament; needs all four hypotheses."""
    source = RUNS / "tournament.csv"
    if not tournament.has_sealed(tournament.load(source)):
        raise ValueError("the final report needs H1-H4, including the sealed agents")
    report.write(source, RESULTS)
    print((RESULTS / "report.md").read_text())


def run_rehearsal() -> None:
    """The same report code on the pilot deals (H1-H3), before unsealing."""
    report.write(RESULTS / "dev" / "pilot.csv", RESULTS / "dev" / "rehearsal")
    print((RESULTS / "dev" / "rehearsal" / "report.md").read_text())


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("step", choices=["gm", "pilot", "rehearsal", "final"])
    step = parser.parse_args().step
    steps = {"gm": run_gm, "pilot": run_pilot, "rehearsal": run_rehearsal, "final": run_final}
    steps[step]()


if __name__ == "__main__":
    main()
