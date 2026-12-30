"""Glosten-Milgrom measurements of PROTOCOL.md section 3."""

import csv
from dataclasses import dataclass
from math import comb
from pathlib import Path

import numpy as np
from numpy.typing import NDArray

MID = 44.0
GRID = np.round(np.arange(0, 501) * 0.01, 2)  # half-spreads 0.00 ... 5.00
BATCHES = 1_000
RESAMPLES = 2_000
SEED = 0


def value_distribution() -> dict[int, float]:
    """Exact distribution of V, enumerated independently of the OCaml solver."""
    counts: dict[int, int] = {}

    def walk(value: int, left: int, total: int, ways: int) -> None:
        if value > 10:
            if left == 0:
                counts[total] = counts.get(total, 0) + ways
            return
        for c in range(min(4, left) + 1):
            walk(value + 1, left - c, total + value * c, ways * comb(4, c))

    walk(1, 8, 0, 1)
    n = comb(40, 8)
    return {v: k / n for v, k in sorted(counts.items())}


def predicted_spread(alpha: float) -> float:
    """Zero-profit spread by bisection, the same definition as lib/gm.ml."""
    d = value_distribution()

    def given(price: float, side: str) -> float:
        def p_trade(v: int) -> float:
            informed = v > price if side == "buy" else v < price
            return alpha * informed + (1 - alpha) / 2

        num = sum(p * p_trade(v) * v for v, p in d.items())
        return num / sum(p * p_trade(v) for v, p in d.items())

    def solve(lo: float, hi: float, side: str) -> float:
        # The gap given(x) - x is positive at lo and negative at hi.
        for _ in range(200):
            mid = (lo + hi) / 2
            if given(mid, side) - mid > 0:
                lo = mid
            else:
                hi = mid
        return (lo + hi) / 2

    ask = solve(MID, max(d), "buy")
    bid = solve(min(d), MID, "sell")
    return ask - bid


def maker_pnl(kind: NDArray[np.str_], value: NDArray[np.float64], h: float) -> NDArray[np.float64]:
    """Maker P&L per arrival for quotes 44 - h / 44 + h."""
    ask, bid = MID + h, MID - h
    informed_buy = (kind == "informed") & (value > ask)
    informed_sell = (kind == "informed") & (value < bid)
    buy = (kind == "noise_buy") | informed_buy
    sell = (kind == "noise_sell") | informed_sell
    return np.where(buy, ask - value, 0.0) + np.where(sell, value - bid, 0.0)


@dataclass(frozen=True)
class Counts:
    batch: NDArray[np.int64]
    kind: NDArray[np.str_]
    value: NDArray[np.float64]
    count: NDArray[np.float64]


def load_counts(path: Path) -> dict[float, Counts]:
    rows: dict[float, list[tuple[int, str, int, int]]] = {}
    with path.open() as f:
        for r in csv.DictReader(f):
            rows.setdefault(float(r["alpha"]), []).append(
                (int(r["batch"]), r["kind"], int(r["value"]), int(r["count"]))
            )
    return {
        a: Counts(
            batch=np.array([x[0] for x in rs]),
            kind=np.array([x[1] for x in rs]),
            value=np.array([x[2] for x in rs], dtype=float),
            count=np.array([x[3] for x in rs], dtype=float),
        )
        for a, rs in rows.items()
    }


def batch_pnl(c: Counts) -> tuple[NDArray[np.float64], NDArray[np.float64]]:
    """P&L sum per (batch, grid point) and arrivals per batch."""
    sums = np.stack(
        [
            np.bincount(c.batch, weights=c.count * maker_pnl(c.kind, c.value, h), minlength=BATCHES)
            for h in GRID
        ],
        axis=1,
    )
    n = np.bincount(c.batch, weights=c.count, minlength=BATCHES)
    return sums, n


def break_even_half_spread(mean_pnl: NDArray[np.float64]) -> float:
    """First grid crossing of mean P&L from negative to non-negative,
    linearly interpolated (section 3). NaN if there is none."""
    if mean_pnl[0] >= 0:
        return 0.0
    for j in range(1, len(GRID)):
        if mean_pnl[j] >= 0:
            p0, p1 = mean_pnl[j - 1], mean_pnl[j]
            return float(GRID[j - 1] + (0 - p0) * (GRID[j] - GRID[j - 1]) / (p1 - p0))
    return float("nan")


@dataclass(frozen=True)
class FirstTrade:
    alpha: float
    predicted: float
    measured: float
    ci95: tuple[float, float]
    ci_family: tuple[float, float]

    @property
    def relative_error(self) -> float:
        return abs(self.measured - self.predicted) / self.predicted

    @property
    def agrees(self) -> bool:
        """Family rule of section 9, item 1: the 98.75% interval contains s*."""
        return self.ci_family[0] <= self.predicted <= self.ci_family[1]


def first_trade(alpha: float, c: Counts) -> FirstTrade:
    sums, n = batch_pnl(c)
    measured = 2 * break_even_half_spread(sums.sum(axis=0) / n.sum())
    rng = np.random.default_rng(SEED)
    boot = np.empty(RESAMPLES)
    for r in range(RESAMPLES):
        pick = rng.integers(0, BATCHES, BATCHES)
        boot[r] = 2 * break_even_half_spread(sums[pick].sum(axis=0) / n[pick].sum())
    family = 0.05 / 4
    q = np.quantile(boot, [0.025, 0.975, family / 2, 1 - family / 2])
    return FirstTrade(
        alpha=alpha,
        predicted=predicted_spread(alpha),
        measured=measured,
        ci95=(float(q[0]), float(q[1])),
        ci_family=(float(q[2]), float(q[3])),
    )


@dataclass(frozen=True)
class RoundSummary:
    maker: str
    round: int
    mean_pnl: float
    ci95: tuple[float, float]
    mean_spread: float


def sequential(path: Path) -> list[RoundSummary]:
    """Mean maker P&L and spread per round; CI from resampling batches."""
    data: dict[tuple[str, int], list[tuple[float, float, int]]] = {}
    with path.open() as f:
        for r in csv.DictReader(f):
            key = (r["maker"], int(r["round"]))
            data.setdefault(key, []).append(
                (float(r["pnl_sum"]), float(r["spread_sum"]), int(r["n"]))
            )
    out = []
    for (maker, rnd), rows in sorted(data.items()):
        pnl = np.array([x[0] for x in rows])
        n = np.array([x[2] for x in rows], dtype=float)
        rng = np.random.default_rng(SEED)
        boot = np.empty(RESAMPLES)
        for i in range(RESAMPLES):
            pick = rng.integers(0, len(rows), len(rows))
            boot[i] = pnl[pick].sum() / n[pick].sum()
        lo, hi = np.quantile(boot, [0.025, 0.975])
        out.append(
            RoundSummary(
                maker=maker,
                round=rnd,
                mean_pnl=float(pnl.sum() / n.sum()),
                ci95=(float(lo), float(hi)),
                mean_spread=float(sum(x[1] for x in rows) / n.sum()),
            )
        )
    return out
