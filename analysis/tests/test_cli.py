import json
from pathlib import Path

import numpy as np
import pytest
from mm_analysis import cli, tournament

HEADER = "agent,opponent,seed,pnl,trades\n"


def test_pilot_writes_n(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    (tmp_path / "dev").mkdir()
    rows = [f"B,F,{s},{v},2" for s, v in enumerate(np.tile([30, -10], 50))]
    (tmp_path / "dev" / "pilot.csv").write_text(HEADER + "\n".join(rows) + "\n")
    monkeypatch.setattr(cli, "RESULTS", tmp_path)
    cli.run_pilot()
    out = json.loads((tmp_path / "dev" / "pilot_summary.json").read_text())
    assert out["pilot_deals"] == 100
    assert out["h1_mean"] == 10.0
    assert out["N"] == 50_000  # sd about 20.1


def test_final_reports_the_four_hypotheses(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    rng = np.random.default_rng(0)
    rows = []
    pairs = [("B", "F"), ("B", "S"), ("BI", "B")] + [
        (a, t) for a in ("B", "F") for t in tournament.SEALED
    ]
    for a, b in pairs:
        shift = 3 if (a, b) == ("B", "F") else 0
        rows += [f"{a},{b},{s},{int(rng.integers(-5, 6)) + shift},1" for s in range(300)]
    (tmp_path / "tournament.csv").write_text(HEADER + "\n".join(rows) + "\n")
    monkeypatch.setattr(cli, "RESULTS", tmp_path)
    monkeypatch.setattr(cli, "RUNS", tmp_path)
    cli.run_final()
    out = json.loads((tmp_path / "report.json").read_text())
    assert [c["name"][:2] for c in out["comparisons"]] == ["H1", "H2", "H3", "H4"]
    assert out["comparisons"][0]["claimed"] is True
    assert len(out["pairs"]) == len(pairs)
    assert "| H1 B vs F | 300 |" in (tmp_path / "report.md").read_text()


def test_final_refuses_without_sealed_agents(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    rows = [f"{a},{b},1,1,1" for a, b in [("B", "F"), ("B", "S"), ("BI", "B")]]
    (tmp_path / "tournament.csv").write_text(HEADER + "\n".join(rows) + "\n")
    monkeypatch.setattr(cli, "RESULTS", tmp_path)
    monkeypatch.setattr(cli, "RUNS", tmp_path)
    with pytest.raises(ValueError, match="H1-H4"):
        cli.run_final()


def test_pair_with_no_trades_has_no_ci(tmp_path: Path) -> None:
    from mm_analysis import report

    src = tmp_path / "t.csv"
    src.write_text(HEADER + "S,T3,1,0,0\nS,T3,2,0,0\nB,F,1,2,1\nB,F,2,4,1\n")
    rows = report.pair_rows(tournament.load(src))
    assert rows[0]["note"] == "no trades" and rows[0]["ci"] is None
    assert rows[1]["mean"] == 3.0


def test_gm_summaries(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    runs = tmp_path / "runs"
    runs.mkdir()
    # Each batch: one informed trader at V = 50 and one noise buyer at V = 44.
    # Maker P&L at half-spread h: informed buy (44 + h - 50) + noise buy (h),
    # zero at h = 3, so the measured spread is 6 in every resample.
    lines = ["alpha,batch,kind,value,count"]
    for b in range(1000):
        lines += [f"0.30,{b},informed,50,1", f"0.30,{b},noise_buy,44,1"]
    (runs / "gm_first_trade_counts.csv").write_text("\n".join(lines) + "\n")
    seq = ["maker,batch,round,pnl_sum,spread_sum,n"]
    seq += [f"updating,{b},0,{(-1) ** b * 0.5},3.0,1" for b in range(10)]
    (runs / "gm_sequential_batches.csv").write_text("\n".join(seq) + "\n")
    monkeypatch.setattr(cli, "RESULTS", tmp_path)
    monkeypatch.setattr(cli, "RUNS", runs)
    cli.run_gm()
    first = (tmp_path / "gm_first_trade.csv").read_text().splitlines()[1].split(",")
    assert float(first[2]) == pytest.approx(6.0)
    assert first[3:5] == ["6.0000", "6.0000"]
    second = (tmp_path / "gm_sequential.csv").read_text().splitlines()[1].split(",")
    assert second[:2] == ["updating", "0"]
    assert float(second[2]) == 0.0
    assert float(second[5]) == 3.0


def test_ranking_and_p_format(tmp_path: Path) -> None:
    from mm_analysis import report

    src = tmp_path / "t.csv"
    src.write_text(HEADER + "A,B,1,4,1\nA,C,1,2,1\nB,C,1,-6,1\n")
    # A: (4 + 2) / 2 = 3; B: (-4 - 6) / 2 = -5; C: (-2 + 6) / 2 = 2
    assert report.ranking(tournament.load(src)) == [("A", 3.0), ("C", 2.0), ("B", -5.0)]
    assert report.fmt_p(0.0) == "< 1e-300"
    assert report.fmt_p(0.0123) == "0.012"
