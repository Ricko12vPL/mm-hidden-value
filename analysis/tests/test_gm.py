import numpy as np
import pytest
from mm_analysis import gm


def test_value_distribution_moments() -> None:
    d = gm.value_distribution()
    mean = sum(v * p for v, p in d.items())
    var = sum((v - mean) ** 2 * p for v, p in d.items())
    assert sum(d.values()) == pytest.approx(1.0)
    assert mean == pytest.approx(44.0)
    assert var == pytest.approx(54.153846, abs=1e-6)
    assert (min(d), max(d)) == (12, 76)


@pytest.mark.parametrize(
    ("alpha", "spread"), [(0.1, 1.1868), (0.2, 2.3948), (0.3, 3.6519), (0.5, 6.4576)]
)
def test_python_solver_reproduces_the_ocaml_prediction(alpha: float, spread: float) -> None:
    # Values from `make predict` (OCaml), recorded in PROTOCOL.md section 3.
    assert gm.predicted_spread(alpha) == pytest.approx(spread, abs=5e-5)


def test_maker_pnl_by_hand() -> None:
    kind = np.array(["informed", "informed", "informed", "noise_buy", "noise_sell"])
    value = np.array([50.0, 40.0, 44.0, 50.0, 50.0])
    # h = 1: ask 45, bid 43. informed V=50 buys (45-50), V=40 sells (40-43),
    # V=44 passes; noise buy pays 45 for 50; noise sell receives 43 for 50.
    assert gm.maker_pnl(kind, value, 1.0).tolist() == [-5.0, -3.0, 0.0, -5.0, 7.0]


def test_break_even_interpolates_between_grid_points() -> None:
    curve = np.concatenate([[-2.0, -1.0, 1.0], np.ones(len(gm.GRID) - 3)])
    assert gm.break_even_half_spread(curve) == pytest.approx(0.015)
    assert gm.break_even_half_spread(np.ones(len(gm.GRID))) == 0.0
    assert np.isnan(gm.break_even_half_spread(-np.ones(len(gm.GRID))))


def test_exact_expected_counts_recover_the_prediction() -> None:
    # Every batch holds the exact expected mix of arrivals. Mean P&L is then
    # linear in h between integers, so interpolation on the 0.01 grid
    # recovers the exact zero-profit spread.
    alpha = 0.3
    d = gm.value_distribution()
    rows = [
        (kind, v, p * w)
        for v, p in d.items()
        for kind, w in (
            ("informed", alpha),
            ("noise_buy", (1 - alpha) / 2),
            ("noise_sell", (1 - alpha) / 2),
        )
    ]
    batch = np.repeat(np.arange(gm.BATCHES), len(rows))
    tiled = rows * gm.BATCHES
    counts = gm.Counts(
        batch=batch,
        kind=np.array([r[0] for r in tiled]),
        value=np.array([r[1] for r in tiled], dtype=float),
        count=np.array([r[2] for r in tiled]),
    )
    sums, n = gm.batch_pnl(counts)
    measured = 2 * gm.break_even_half_spread(sums.sum(axis=0) / n.sum())
    assert measured == pytest.approx(gm.predicted_spread(alpha), abs=1e-6)
