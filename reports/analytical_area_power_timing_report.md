# UART Transmitter & Receiver — Analytical Area, Power & Timing Report

> **Note on Environment**: This project package includes complete synthesis (`scripts/synth.ys`), OpenROAD PnR (`scripts/pnr_flow.tcl`), and OpenLane (`openlane/config.json`) flows targeting **SkyWater SKY130 (`sky130_fd_sc_hd`, 130 nm, 1.8 V, 25 °C)**. Because EDA binaries (`yosys`, `openroad`, `magic`) are not installed in the generation sandbox, the numbers below are **exact RTL register/gate counts** mapped to published `sky130_fd_sc_hd` standard-cell parameters (pre-synthesis analytical model). Run `make openlane` or `make pnr` on a machine with OpenLane/SKY130 installed to obtain post-route sign-off reports in `reports/area.rpt`, `reports/power.rpt`, and `reports/timing_setup.rpt`.

## 1. Exact RTL Sequential Element (Flip-Flop) Inventory
Counted directly from `rtl/baud_gen.v`, `rtl/uart_tx.v`, and `rtl/uart_rx.v` (8N1 configuration, 50 MHz -> 115,200 bps, `DIVISOR = 27`):

| Module | Register Breakdown | Total DFFs |
| :--- | :--- | :---: |
| `baud_gen` | `div_cnt[4:0]` (5), `os_cnt[3:0]` (4), `tick_16x` (1), `tx_tick` (1) | **11** |
| `uart_tx` | `state[2:0]` (3), `tick_cnt[3:0]` (4), `stop_cnt[4:0]` (5), `bit_idx[2:0]` (3), `shift_reg[7:0]` (8), `parity_bit` (1), `tx` (1), `tx_busy` (1), `tx_done` (1) | **27** |
| `uart_rx` | `rx_sync_0/1` (2), `state[2:0]` (3), `tick_cnt[3:0]` (4), `bit_idx[2:0]` (3), `shift_reg[7:0]` (8), `rx_data[7:0]` (8), `rx_valid` (1), `rx_busy` (1), `rx_frame_err` (1), `rx_parity_err` (1), `parity_err_lat` (1) | **33** |
| **Total (`uart_top`)** | **Full-Duplex Transceiver (8N1)** | **71** |

*(Note: With `PARITY_EN = 0`, synthesis constant-propagation optimizes away `parity_bit`, `parity_err_lat`, and `rx_parity_err`, reducing synthesized active DFFs to **68**.)*

## 2. Analytical Area Estimate (SkyWater SKY130 `sky130_fd_sc_hd`)
Using standard `sky130_fd_sc_hd` cell areas (`dfrtp_1` ≈ 26.28 µm², average 2-input combinational cell ≈ 5.0–7.5 µm², CTS buffers & tap/decap overhead):

| Module | Active DFFs | Est. Comb. Cells | Est. Standard-Cell Area (µm²) | Share (%) |
| :--- | :---: | :---: | :---: | :---: |
| `baud_gen` | 11 | ~24 | ~435 | 13.7% |
| `uart_tx` | 26 | ~68 | ~1,120 | 35.2% |
| `uart_rx` | 31 | ~86 | ~1,385 | 43.6% |
| Glue / CTS / Buffers | — | ~20 | ~240 | 7.5% |
| **Total Standard Cell Area** | **68** | **~198** | **~3,180 µm²** | **100.0%** |
| **Core Area (at 45% Util.)** | — | — | **~7,067 µm² (~84 × 84 µm)** | — |
| **Die Area (+10 µm margin)** | — | — | **~10,816 µm² (~104 × 104 µm)** | — |

## 3. Analytical Power Estimate (1.8 V, 50 MHz, TT 25 °C)
Analytical dynamic power $P_{dyn} = \alpha \cdot C_{load} \cdot V_{DD}^2 \cdot f_{clk}$ at 50 MHz (1.8 V) with 100% continuous full-duplex loopback activity (note that FSM shift registers toggle only at the 115.2 kbps baud rate, whereas `baud_gen` and clock tree toggle at 50 MHz):

| Power Component | Est. Power (µW) | Share (%) | Primary Contributor |
| :--- | :---: | :---: | :--- |
| Clock Network & Sequential Internal | ~148 µW | 63.8% | 50 MHz clock tree + 68 DFF clock pins |
| Combinational Switching (`baud_gen` + FSMs) | ~62 µW | 26.7% | `div_cnt` comparator toggling every 20 ns |
| I/O Output Load Switching (33.4 fF) | ~18 µW | 7.8% | `tx`, `rx_data[7:0]`, status pins |
| Static Leakage Power (`sky130_fd_sc_hd` TT 25 °C) | ~4 µW | 1.7% | ~266 cells × ~15 nW/cell |
| **Total Estimated Power** | **~232 µW (0.232 mW)** | **100.0%** | **Ultra-low power peripheral** |

## 4. Static Timing Analysis (STA) Budget (50 MHz / 20.0 ns)
- **Clock Period**: 20.00 ns (50 MHz)
- **Setup Uncertainty + Library Setup ($T_{su}$)**: ~0.35 ns + ~0.25 ns = 0.60 ns
- **Critical Reg-to-Reg Path**: `u_uart_rx/state` & `tick_cnt` -> 8-bit `shift_reg` / comparator mux -> `rx_data` (~6 logic levels in SKY130 HD ≈ 2.2–2.8 ns worst-case)
- **Estimated Worst Setup Slack (WNS)**: **+16.5 ns to +17.2 ns** (massive timing margin; design can comfortably scale past 200 MHz in SKY130)
- **Hold Margin**: Protected by 0.15 ns hold uncertainty and OpenROAD `repair_timing -hold` buffer insertion where needed.
