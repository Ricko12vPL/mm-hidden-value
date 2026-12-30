import numpy as np
import pytest
from mm_analysis import stats


def test_holm_matches_hand_computation() -> None:
    # sorted: 0.005*4=0.02, 0.01*3=0.03, 0.03*2=0.06, 0.04*1=0.04 -> running max 0.06
    assert stats.holm([0.01, 0.04, 0.03, 0.005]) == pytest.approx([0.03, 0.06, 0.06, 0.02])


def test_holm_caps_at_one() -> None:
    assert stats.holm([0.6, 0.9]) == [1.0, 1.0]


def test_bootstrap_ci_is_deterministic_and_brackets_the_mean() -> None:
    v = np.random.default_rng(1).normal(2.0, 1.0, 500)
    lo, hi = stats.bootstrap_mean_ci(v, resamples=2000)
    assert lo < v.mean() < hi
    assert stats.bootstrap_mean_ci(v, resamples=2000) == (lo, hi)
    assert hi - lo == pytest.approx(2 * 1.96 / np.sqrt(500), rel=0.15)


@pytest.mark.parametrize(
    ("sd", "n"), [(10.0, 10_000), (20.0, 50_000), (12.0, 10_000), (14.0, 20_000), (100.0, 100_000)]
)
def test_sample_size_rule(sd: float, n: int) -> None:
    # 1.96 * sd / sqrt(N) <= 0.25 at the smallest listed N, else 100,000
    assert stats.sample_size(sd) == n


@pytest.mark.parametrize(
    ("p_holm", "ci", "claimed"),
    [
        (0.01, (0.1, 0.5), True),
        (0.01, (-0.1, 0.5), False),
        (0.2, (0.1, 0.5), False),
        (0.001, (-0.5, -0.1), True),
    ],
)
def test_claim_rule(p_holm: float, ci: tuple[float, float], claimed: bool) -> None:
    c = stats.Comparison("x", 100, 0.0, ci, p_holm, p_holm)
    assert c.claimed is claimed


def test_compare_applies_holm_across_the_family() -> None:
    rng = np.random.default_rng(0)
    out = stats.compare({"strong": rng.normal(1, 1, 400), "null": rng.normal(0, 1, 400)})
    assert out[0].claimed
    assert out[0].p_holm == pytest.approx(min(1.0, 2 * out[0].p))
