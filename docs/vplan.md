# Verification Plan

Every spec feature maps to at least one check (scoreboard or assertion) and one coverage point.

## 1. Feature → test → check → coverage

| ID | Feature (spec §) | Stimulus / test | Checked by | Coverage point | Status |
|---|---|---|---|---|---|
| F01 | Register reset values (§2) | `reg_reset` | RAL `uvm_reg_hw_reset_seq` | all regs read | ☐ |
| F02 | Register R/W access (§2) | `reg_bit_bash` | RAL `uvm_reg_bit_bash_seq` | all RW bits toggled | ☐ |
| F03 | Unmapped address → PSLVERR (§1) | `reg_illegal` | scoreboard | illegal-addr bin | ☐ |
| F04 | TX frame format (§3) | `tx_random` | UART monitor + scoreboard | parity × stop × baud | ☐ |
| F05 | RX sampling (§3) | `rx_random` | scoreboard | parity × stop × baud | ☐ |
| F06 | TX/RX FIFO full/empty (§2) | `fifo_full_overflow` | scoreboard + STATUS check | FIFO level bins | ☐ |
| F07 | RX overrun (§2) | `fifo_full_overflow` | scoreboard | overrun bin | ☐ |
| F08 | Parity / frame error (§3) | `error_inject` | scoreboard | error-type bins | ☐ |
| F09 | Interrupts + W1C (§2) | `irq` | scoreboard + SVA on irq | source × enable × clear | ☐ |
| F10 | Loopback (§2) | `loopback` | scoreboard | loopback × config | ☐ |
| F11 | Reset mid-frame | `reset_mid_transfer` | scoreboard | reset-during-frame bin | ☐ |
| F12 | APB protocol | all tests | SVA in `apb_if` | assertion coverage | ☐ |

## 2. Coverage goals
- Functional coverage: 100%, or each waived bin justified below.
- Assertion coverage: every property both triggered and passed.
- Code coverage (if the simulator supports it): line/branch ≥ 95%, with exclusions explained.

## 3. Waivers
| Bin | Reason |
|---|---|

## 4. Bug-injection results (week 4)
| Bug ID | Description (`ifdef` flag) | Caught by (test / assertion) | Sim time to detect |
|---|---|---|---|
| B01 | | | |

## 5. Regression summary
| Date | Seeds | Pass | Fail | Functional cov | Notes |
|---|---|---|---|---|---|
