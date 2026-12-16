# UART Transmitter & Receiver — Complete RTL-to-GDSII Project

## Overview
This repository implements a complete, parameterized, FSM-based **Full-Duplex UART Transmitter and Receiver** (`uart_top`) designed for an end-to-end **RTL-to-GDSII** ASIC physical design flow targeting the open-source **SkyWater SKY130 (`sky130_fd_sc_hd`) 130 nm PDK**.

### Key Specifications
- **Clock Frequency**: 50 MHz (`20.0 ns` period)
- **Baud Rate**: 115,200 bps (16× oversampling, `DIVISOR = 27`, `+0.47%` baud error — well within the ±2.5% UART tolerance)
- **Frame Format**: 8N1 default (parameterized `DATA_BITS`, `PARITY_EN`, `PARITY_ODD`, `STOP_BITS`)
- **Receiver Hardening**: 2-FF input synchronizer, mid-bit sampling (tick 7 for start, tick 15 for data/stop), start-bit glitch rejection, framing & parity error flags

## Directory Structure
```
uart_rtl_to_gdsii_project/
├── Makefile                        # Automation targets (sim, pyverify, synth, pnr, openlane)
├── README.md                       # Project documentation
├── rtl/
│   ├── baud_gen.v                  # 16x oversampling baud rate generator
│   ├── uart_tx.v                   # FSM-based UART Transmitter
│   ├── uart_rx.v                   # FSM-based UART Receiver with 2-FF sync
│   └── uart_top.v                  # Full-duplex top-level wrapper + loopback
├── tb/
│   └── tb_uart_top.v               # Self-checking Verilog-2001 testbench
├── constraints/
│   └── uart_top.sdc                # Synopsys Design Constraints (50 MHz)
├── openlane/
│   └── config.json                 # OpenLane RTL-to-GDSII configuration (SKY130)
├── scripts/
│   ├── synth.ys                    # Yosys synthesis script
│   ├── pnr_flow.tcl                # OpenROAD floorplan, placement, CTS, routing & STA
│   └── verify_uart_model.py        # Cycle-accurate Python RTL verification & VCD generator
├── sim/
│   └── uart_sim.vcd                # Verified VCD waveform for 0xA3 frame
└── reports/
    └── analytical_area_power_timing_report.md
```

## Quick Start
1. **Run Cycle-Accurate Verification (Python 3 only)**:
   ```bash
   make pyverify
   ```
2. **Run Verilog Simulation (Icarus Verilog + GTKWave)**:
   ```bash
   make sim
   make wave
   ```
3. **Run Full RTL-to-GDSII Flow (OpenLane + SkyWater SKY130)**:
   ```bash
   make openlane
   ```
   Or step-by-step with Yosys + OpenROAD:
   ```bash
   export PDK_ROOT=/path/to/sky130A
   make pnr
   ```
