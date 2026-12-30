"""report.md and report.json for a tournament file (PROTOCOL.md sections 6-7)."""

import hashlib
import json
from dataclasses import asdict
from pathlib import Path

from mm_analysis import stats, tournament


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def pair_rows(table: tournament.Table) -> list[dict[str, object]]:
    """Every pair once, from the first-listed agent's side. A pair with no
    executed trade in any deal is reported as "no trades", without a CI."""
    rows: list[dict[str, object]] = []
    for a, b in table:
        n_trades = tournament.trades(table, a, b)
        v = tournament.values(table, a, b)
        row: dict[str, object] = {"agent": a, "opponent": b, "deals": len(v), "trades": n_trades}
        if n_trades == 0:
            row |= {"mean": 0.0, "ci": None, "note": "no trades"}
        else:
            row |= {"mean": float(v.mean()), "ci": stats.bootstrap_mean_ci(v), "note": ""}
        rows.append(row)
    return rows


def fmt_ci(ci: object) -> str:
    if not isinstance(ci, tuple):
        return "-"
    return f"[{ci[0]:.3f}, {ci[1]:.3f}]"


def markdown(
    source: Path, comparisons: list[stats.Comparison], pairs: list[dict[str, object]]
) -> str:
    lines = [
        f"# Tournament report: `{source}`",
        "",
        f"SHA-256 of the per-deal file: `{sha256(source)}`",
        "",
        "## Pre-registered comparisons (Holm-corrected)",
        "",
        "| Comparison | Deals | Mean P&L per deal | 95% CI | p | Holm p | Claimed |",
        "|---|---|---|---|---|---|---|",
    ]
    for c in comparisons:
        lines.append(
            f"| {c.name} | {c.n} | {c.mean:.3f} | {fmt_ci(c.ci)} | {c.p:.2g} | {c.p_holm:.2g} "
            f"| {'yes' if c.claimed else 'no'} |"
        )
    lines += [
        "",
        "Claimed: Holm p < 0.05 and the 95% CI excludes 0.",
        "",
        "## All pairs (mean P&L per deal of the agent, seats swapped)",
        "",
        "| Agent | Opponent | Deals | Trades | Mean | 95% CI |",
        "|---|---|---|---|---|---|",
    ]
    for r in pairs:
        ci = r["note"] or fmt_ci(r["ci"])
        lines.append(
            f"| {r['agent']} | {r['opponent']} | {r['deals']} | {r['trades']} "
            f"| {float(str(r['mean'])):.3f} | {ci} |"
        )
    return "\n".join(lines) + "\n"


def write(source: Path, out_dir: Path) -> list[stats.Comparison]:
    table = tournament.load(source)
    comparisons = stats.compare(tournament.hypotheses(table))
    pairs = pair_rows(table)
    out_dir.mkdir(parents=True, exist_ok=True)
    payload = {
        "source": str(source),
        "sha256": sha256(source),
        "comparisons": [asdict(c) | {"claimed": c.claimed} for c in comparisons],
        "pairs": pairs,
    }
    (out_dir / "report.json").write_text(json.dumps(payload, indent=2) + "\n")
    (out_dir / "report.md").write_text(markdown(source, comparisons, pairs))
    return comparisons
