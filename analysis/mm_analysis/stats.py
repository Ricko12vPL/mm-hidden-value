"""Uncertainty and tests of PROTOCOL.md section 6.

Deals are independent by construction, so the bootstrap resamples deals.
"""

from dataclasses import dataclass

import numpy as np
from numpy.typing import NDArray
from scipy import stats

RESAMPLES = 10_000
SEED = 0
ALPHA = 0.05


def bootstrap_mean_ci(
    values: NDArray[np.float64], resamples: int = RESAMPLES, seed: int = SEED, level: float = 0.95
) -> tuple[float, float]:
    """Percentile interval of the mean from resampling the values with replacement."""
    rng = np.random.default_rng(seed)
    n = len(values)
    means = np.empty(resamples)
    for r in range(resamples):
        means[r] = values[rng.integers(0, n, n)].mean()
    tail = (1 - level) / 2
    lo, hi = np.quantile(means, [tail, 1 - tail])
    return float(lo), float(hi)


def t_test_p(values: NDArray[np.float64]) -> float:
    """Two-sided one-sample t-test of the mean against 0."""
    return float(stats.ttest_1samp(values, 0.0).pvalue)


def holm(p_values: list[float]) -> list[float]:
    """Holm step-down adjusted p-values, in the input order."""
    m = len(p_values)
    order = sorted(range(m), key=lambda i: p_values[i])
    adjusted = [0.0] * m
    running = 0.0
    for rank, i in enumerate(order):
        running = max(running, (m - rank) * p_values[i])
        adjusted[i] = min(1.0, running)
    return adjusted


@dataclass(frozen=True)
class Comparison:
    name: str
    n: int
    mean: float
    ci: tuple[float, float]
    p: float
    p_holm: float

    @property
    def claimed(self) -> bool:
        """Claim rule: Holm-adjusted p < 0.05 and the 95% CI excludes 0."""
        return self.p_holm < ALPHA and (self.ci[0] > 0 or self.ci[1] < 0)


def compare(named_values: dict[str, NDArray[np.float64]]) -> list[Comparison]:
    """Mean, bootstrap CI, t-test and Holm over one family of comparisons."""
    names = list(named_values)
    p = [t_test_p(named_values[k]) for k in names]
    adjusted = holm(p)
    return [
        Comparison(
            name=k,
            n=len(named_values[k]),
            mean=float(named_values[k].mean()),
            ci=bootstrap_mean_ci(named_values[k]),
            p=p[i],
            p_holm=adjusted[i],
        )
        for i, k in enumerate(names)
    ]


SAMPLE_SIZES = (10_000, 20_000, 50_000, 100_000)
TARGET_HALF_WIDTH = 0.25


def sample_size(pilot_sd: float) -> int:
    """Smallest N with 1.96 sd / sqrt(N) <= 0.25, else 100,000 (section 6)."""
    for n in SAMPLE_SIZES:
        if 1.96 * pilot_sd / np.sqrt(n) <= TARGET_HALF_WIDTH:
            return n
    return SAMPLE_SIZES[-1]
