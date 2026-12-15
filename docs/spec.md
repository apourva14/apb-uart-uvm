# APB UART — Design Specification (v0.2)

The testbench checks the design against this document, not against the RTL.
Change the spec first, then the RTL, then the testbench.

## 1. Overview
- APB3 slave, 32-bit data bus, 8-bit address, word-aligned registers.
- No wait states: `PREADY` is always 1.
- Access to an unmapped address: `PSLVERR = 1`, write ignored, read returns 0.
- 8 data bits, LSB first; optional parity (even/odd); 1 or 2 stop bits.
- TX and RX FIFOs, each `FIFO_DEPTH` (default 16) entries.
- One level-sensitive interrupt: `irq = |(INT_STATUS & INT_EN)`.

## 2. Register map

| Offset | Name | Access | Reset | Description |
|---|---|---|---|---|
| 0x00 | DATA | W / R | 0x0 | Write: push `PWDATA[7:0]` into TX FIFO (dropped if full). Read: pop RX FIFO (returns 0 if empty). |
| 0x04 | STATUS | RO | 0x5 | [0] tx_empty, [1] tx_full, [2] rx_empty, [3] rx_full, [4] tx_busy |
| 0x08 | CTRL | RW | 0x0 | [0] enable, [1] parity_en, [2] parity_odd, [3] two_stop, [4] loopback (TX shifter feeds RX internally; `txd` held at 1 and `rxd` ignored) |
| 0x0C | BAUD_DIV | RW | 0x364 | [15:0] clock cycles per bit (0x364 = 868 ≈ 115200 baud at 100 MHz). Values below 4 behave as 4. |
| 0x10 | INT_EN | RW | 0x0 | Enable bits matching INT_STATUS |
| 0x14 | INT_STATUS | W1C | 0x0 | Sticky event flags, cleared by writing 1: [0] rx_data (byte entered RX FIFO), [1] tx_done (TX FIFO and shifter became empty), [2] rx_overrun (byte received while RX FIFO full; byte dropped), [3] parity_err, [4] frame_err (stop bit sampled low) |

Unused bits read as 0 and ignore writes. Writes to STATUS (read-only) are ignored and do not set `PSLVERR`.

## 3. Serial behavior
- Line idles high. Frame: start (0), 8 data bits LSB first, optional parity, 1–2 stop bits (1).
- Even parity: parity bit = XOR of the data bits (total number of 1s, parity included, is even). Odd parity: its inverse.
- `rxd` passes through a 2-flop synchronizer (`sync_2ff`) before any logic uses it. In loopback mode RX listens to the TX shifter output directly (it is already synchronous). RX detects the start bit's falling edge, confirms it is still low at half a bit period (otherwise it is treated as a glitch and ignored), then samples each bit at its center.
- RX checks every stop bit: with `two_stop = 1` it samples both, and `frame_err` is set if either is low. It is ready for the next start edge right after sampling the last stop bit (at its center).
- A byte with a parity or framing error is **still pushed** into the RX FIFO and the error flag is set.
- When `enable = 0`: TX does not start new frames, RX does not detect new start bits. A frame already in flight finishes. FIFOs keep their contents, and DATA writes still push into the TX FIFO.
- TX sends back-to-back frames with no idle time between them while the TX FIFO has data.

## 4. Decisions (resolved)
- [x] **Writing `CTRL` or `BAUD_DIV` mid-frame does not affect the frame in flight.** TX latches `parity_en`, `parity_odd`, `two_stop` and the clamped divisor when it leaves IDLE (start bit begins); RX latches them when it detects the start edge. Only `loopback` takes effect immediately.
- [x] **Reading DATA when the RX FIFO is empty returns 0 and sets no error flag** (no `PSLVERR`, no INT_STATUS bit).
- [x] **`tx_done` is an edge event:** set once, on the cycle the TX FIFO and the TX shifter have *both* become empty (rising edge of `tx_empty && !tx_busy`). It is not set at reset and does not re-assert while TX stays idle.
- [x] **W1C vs. hardware set in the same cycle: the set wins**, so no event is lost.
- [x] **RX overrun:** if a byte completes while the RX FIFO is full, it is dropped and `rx_overrun` is set (`rx_data` is not). `parity_err` / `frame_err` are still set for that byte.
