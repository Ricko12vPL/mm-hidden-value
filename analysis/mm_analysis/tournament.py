"""Per-deal values of PROTOCOL.md section 6 from a tournament CSV.

Each unordered pair appears once (agent, opponent); the opponent's P&L on a
deal is the negative of the agent's, because the game is zero-sum.
"""

import csv
from pathlib import Path

import numpy as np
from numpy.typing import NDArray

SEALED = ("T1", "T2", "T3", "T4", "T5", "T6", "T7")

Table = dict[tuple[str, str], dict[int, tuple[int, int]]]  # (a, b) -> seed -> (pnl, trades)


def load(path: Path) -> Table:
    table: Table = {}
    with path.open() as f:
        for r in csv.DictReader(f):
            pair = table.setdefault((r["agent"], r["opponent"]), {})
            seed = int(r["seed"])
            if seed in pair:
                raise ValueError(f"duplicate deal {seed} for {r['agent']} vs {r['opponent']}")
            pair[seed] = (int(r["pnl"]), int(r["trades"]))
    return table


def per_deal(table: Table, a: str, b: str) -> dict[int, int]:
    """a's swapped-seat P&L against b on every deal."""
    if (a, b) in table:
        return {s: v[0] for s, v in table[(a, b)].items()}
    if (b, a) in table:
        return {s: -v[0] for s, v in table[(b, a)].items()}
    raise KeyError(f"no games between {a} and {b}")


def trades(table: Table, a: str, b: str) -> int:
    rows = table.get((a, b)) or table[(b, a)]
    return sum(v[1] for v in rows.values())


def values(table: Table, a: str, b: str) -> NDArray[np.float64]:
    d = per_deal(table, a, b)
    return np.array([d[s] for s in sorted(d)], dtype=float)


def unseen_difference(table: Table) -> NDArray[np.float64]:
    """H4: per deal, mean over T1-T7 of (B against T_k) - (F against T_k)."""
    b = [per_deal(table, "B", t) for t in SEALED]
    f = [per_deal(table, "F", t) for t in SEALED]
    seeds = sorted(b[0])
    return np.array(
        [np.mean([b[k][s] - f[k][s] for k in range(len(SEALED))]) for s in seeds], dtype=float
    )


def has_sealed(table: Table) -> bool:
    return any(t in pair for pair in table for t in SEALED)


def hypotheses(table: Table) -> dict[str, NDArray[np.float64]]:
    """The pre-registered family H1-H4. Without sealed agents (the pilot
    rehearsal) H4 cannot be formed and the family is H1-H3."""
    family = {
        "H1 B vs F": values(table, "B", "F"),
        "H2 B vs S": values(table, "B", "S"),
        "H3 BI vs B": values(table, "BI", "B"),
    }
    if has_sealed(table):
        family["H4 B minus F against T1-T7"] = unseen_difference(table)
    return family
