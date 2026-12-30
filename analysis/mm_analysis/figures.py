"""Figure for the sequential Glosten-Milgrom simulation (PROTOCOL.md section 3)."""

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from mm_analysis.gm import RoundSummary  # noqa: E402


def sequential(rows: list[RoundSummary], out: Path) -> None:
    fig, (ax_spread, ax_pnl) = plt.subplots(1, 2, figsize=(10, 4))
    for maker, style in (("updating", "o-"), ("static", "s--")):
        rs = [r for r in rows if r.maker == maker]
        rounds = [r.round for r in rs]
        ax_spread.plot(rounds, [r.mean_spread for r in rs], style, label=maker)
        ax_pnl.errorbar(
            rounds,
            [r.mean_pnl for r in rs],
            yerr=[[r.mean_pnl - r.ci95[0] for r in rs], [r.ci95[1] - r.mean_pnl for r in rs]],
            fmt=style,
            capsize=3,
            label=maker,
        )
    ax_spread.set(xlabel="round", ylabel="mean quoted spread", title="Spread (alpha = 0.3)")
    ax_pnl.axhline(0, color="grey", linewidth=0.8)
    ax_pnl.set(xlabel="round", ylabel="maker P&L per round", title="Maker P&L, 95% CI")
    for ax in (ax_spread, ax_pnl):
        ax.legend()
    fig.text(0.01, 0.01, "Simulation, 200,000 games. Code MIT.", fontsize=7)
    fig.tight_layout()
    fig.savefig(out, dpi=120)
    plt.close(fig)
