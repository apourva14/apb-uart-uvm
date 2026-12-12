# APB UART — Design Specification (draft v0.1)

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
| 0x08 | CTRL | RW | 0x0 | [0] enable, [1] parity_en, [2] parity_odd, [3] two_stop, [4] loopback (TX shifter feeds RX internally) |
| 0x0C | BAUD_DIV | RW | 0x364 | [15:0] clock cycles per bit (0x364 = 868 ≈ 115200 baud at 100 MHz). Values below 4 behave as 4. |
| 0x10 | INT_EN | RW | 0x0 | Enable bits matching INT_STATUS |
| 0x14 | INT_STATUS | W1C | 0x0 | Sticky event flags, cleared by writing 1: [0] rx_data (byte entered RX FIFO), [1] tx_done (TX FIFO and shifter became empty), [2] rx_overrun (byte received while RX FIFO full; byte dropped), [3] parity_err, [4] frame_err (stop bit sampled low) |

Unused bits read as 0 and ignore writes.

## 3. Serial behavior
- Line idles high. Frame: start (0), 8 data bits LSB first, optional parity, 1–2 stop bits (1).
- RX detects the start bit's falling edge, confirms it is still low at half a bit period, then samples each bit at its center.
- A byte with a parity or framing error is **still pushed** into the RX FIFO and the error flag is set. (Decide this and keep it consistent; it is a common interview question.)
- When `enable = 0`: TX does not start new frames, RX ignores the line. FIFOs keep their contents.

## 4. Open decisions (resolve before writing RTL)
- [ ] Does writing `CTRL` mid-frame affect the frame in flight? (Suggested: no — configuration is latched at the start bit.)
- [ ] Does reading DATA when RX is empty set an error flag?
- [ ] Is `tx_done` an edge event (set once) or held while idle?
