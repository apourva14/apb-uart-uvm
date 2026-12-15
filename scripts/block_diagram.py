import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

out = sys.argv[1]
fig, ax = plt.subplots(figsize=(14, 6.2), dpi=150)
ax.set_xlim(-12, 136); ax.set_ylim(0, 62); ax.axis("off")

INK, MUTED, EDGE = "#1f2328", "#57606a", "#8c959f"
FILL = {"regs": "#ddf4ff", "fifo": "#fff8c5", "fsm": "#dafbe1", "sync": "#ffebe9", "mux": "#f6f8fa"}

def box(x, y, w, h, title, sub, kind):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.3,rounding_size=1.2",
                                fc=FILL[kind], ec=INK, lw=1.3))
    n = sub.count("\n") + 1 if sub else 0
    ax.text(x + w/2, y + h/2 + (1.4 + (n - 1) * 1.6 if sub else 0), title, ha="center", va="center",
            fontsize=10.5, fontweight="bold", color=INK, family="monospace")
    if sub:
        ax.text(x + w/2, y + h/2 - 1.9 - (n - 1) * 0.5, sub, ha="center", va="center",
                fontsize=7.8, color=MUTED, linespacing=1.35)

def arrow(x0, y0, x1, y1, label=None, lx=0, ly=1.3, color=INK):
    ax.annotate("", xy=(x1, y1), xytext=(x0, y0),
                arrowprops=dict(arrowstyle="-|>", lw=1.3, color=color, shrinkA=0, shrinkB=0))
    if label:
        ax.text((x0+x1)/2 + lx, (y0+y1)/2 + ly, label, ha="center", va="bottom",
                fontsize=7.8, color=MUTED, family="monospace")

def line(xs, ys, color=INK):
    ax.plot(xs, ys, color=color, lw=1.3, solid_capstyle="butt")

# DUT boundary
ax.add_patch(FancyBboxPatch((14, 4), 108, 52, boxstyle="round,pad=0.3,rounding_size=2",
                            fc="none", ec=EDGE, lw=1.2, ls=(0, (5, 3))))
ax.text(15.5, 53.6, "apb_uart  (top level)", fontsize=9, color=MUTED, family="monospace")

# Blocks
box(18, 14, 18, 32, "uart_regs", "APB decode\nCTRL · BAUD_DIV\nINT_EN\nINT_STATUS (W1C)", "regs")
box(47, 38, 17, 9, "sync_fifo", "TX · 16 × 8", "fifo")
box(47, 17, 17, 9, "sync_fifo", "RX · 16 × 8", "fifo")
box(74, 38, 16, 9, "uart_tx", "transmit FSM", "fsm")
box(74, 17, 16, 9, "uart_rx", "receive FSM · mid-bit", "fsm")
box(106, 6.5, 13, 7, "sync_2ff", "2-flop sync", "sync")
# loopback mux (trapezoid)
# wide (input) side on the right, narrow (output) side on the left
ax.add_patch(plt.Polygon([[96, 19], [101, 16.5], [101, 26.5], [96, 24]], closed=True,
                         fc=FILL["mux"], ec=INK, lw=1.3))
ax.text(98.6, 21.5, "mux", ha="center", va="center", fontsize=7, rotation=90, family="monospace")
ax.text(98.5, 27.6, "loopback", ha="center", fontsize=7.5, color=MUTED, family="monospace")
ax.text(101.6, 24.6, "1", fontsize=7, color=MUTED, family="monospace")
ax.text(101.6, 17.0, "0", fontsize=7, color=MUTED, family="monospace")

# APB in
arrow(-10, 34, 18, 34, "APB3 slave", ly=1.0)
ax.text(-10, 31.5, "in:  psel penable pwrite\n     paddr pwdata\nout: prdata pready pslverr", fontsize=7,
        color=MUTED, family="monospace", va="top")

# regs -> TX fifo (push), TX fifo -> tx (pop)
arrow(36.3, 42.5, 47, 42.5, "push", ly=0.6)
arrow(64.3, 42.5, 74, 42.5, "dout / pop", ly=0.6)
# RX: rx -> fifo -> regs
arrow(74, 21.5, 64.3, 21.5, "push", ly=0.6)
arrow(47, 21.5, 36.3, 21.5, "dout / pop", ly=0.6)

# txd out: tx -> mux gate -> txd pin
line([90.3, 126], [42.5, 42.5])
arrow(126, 42.5, 130, 42.5)
ax.text(131, 42.5, "txd", va="center", fontsize=10, fontweight="bold", family="monospace")
ax.text(114, 44.0, "txd = loopback ? 1 : tx line", fontsize=7.3, color=MUTED, family="monospace", ha="center")
# loopback tap: tx line down to the mux '1' input (right side)
ax.plot([104], [42.5], "o", color=INK, ms=3.5)
line([104, 104], [42.5, 24.5])
arrow(104, 24.5, 101, 24.5)
ax.text(104.9, 33.5, "tx line", fontsize=7.3, color=MUTED, family="monospace", rotation=90, va="center", ha="left")
# mux output -> rx
arrow(96, 21.5, 90.3, 21.5, "rx_in", ly=0.6)
# rxd pin -> sync_2ff -> mux '0' input (right side)
arrow(130, 10, 119.3, 10)
ax.text(131, 10, "rxd", va="center", fontsize=10, fontweight="bold", family="monospace")
ax.text(125, 11.3, "async", fontsize=7.3, color=MUTED, family="monospace", ha="center")
line([106, 103.5, 103.5], [10, 10, 18.5])
arrow(103.5, 18.5, 101, 18.5)
ax.text(102.5, 12.2, "rxd_sync", fontsize=7, color=MUTED, family="monospace", ha="right")

# irq + status
arrow(27, 14, 27, 0.6)
ax.text(28.2, 1.3, "irq = |(INT_STATUS & INT_EN)", fontsize=8.5, family="monospace", fontweight="bold")
ax.text(37.5, 31.5, "STATUS: full/empty, tx_busy\nevents: rx_data, tx_done,\noverrun, parity_err, frame_err",
        fontsize=7.3, color=MUTED, family="monospace", va="center")
ax.text(66, 31.5, "config latched at the start bit:\nenable · parity_en/odd · two_stop\nbaud_div (min 4)",
        fontsize=7.3, color=MUTED, family="monospace", va="center")

ax.text(62, 60.2, "APB UART — block diagram", ha="center", fontsize=13, fontweight="bold", color=INK)
fig.savefig(out, bbox_inches="tight", facecolor="white")
print("wrote", out)
