from pathlib import Path

import numpy as np
import pytest
from mm_analysis import tournament


def write(path: Path, rows: list[str]) -> Path:
    path.write_text("agent,opponent,seed,pnl,trades\n" + "\n".join(rows) + "\n")
    return path


def test_per_deal_negates_the_other_side(tmp_path: Path) -> None:
    t = tournament.load(write(tmp_path / "t.csv", ["B,F,1,3,4", "B,F,2,-1,2"]))
    assert tournament.values(t, "B", "F").tolist() == [3.0, -1.0]
    assert tournament.values(t, "F", "B").tolist() == [-3.0, 1.0]
    assert tournament.trades(t, "F", "B") == 6


def test_duplicate_deal_is_an_error(tmp_path: Path) -> None:
    with pytest.raises(ValueError, match="duplicate"):
        tournament.load(write(tmp_path / "t.csv", ["B,F,1,3,4", "B,F,1,3,4"]))


def test_unseen_difference_averages_over_sealed_agents(tmp_path: Path) -> None:
    rows = []
    for k, t in enumerate(tournament.SEALED):
        rows += [f"B,{t},1,{k},1", f"F,{t},1,0,1", f"B,{t},2,-1,1", f"F,{t},2,1,1"]
    tab = tournament.load(write(tmp_path / "t.csv", rows))
    # deal 1: mean of k - 0 over k = 0..6 is 3; deal 2: B gets -1, F gets 1 -> -2
    assert tournament.unseen_difference(tab).tolist() == [3.0, -2.0]
    assert np.isfinite(tournament.unseen_difference(tab)).all()
