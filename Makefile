#=============================================================================
# Makefile for UART Transmitter & Receiver RTL-to-GDSII Project
#=============================================================================
SIM_OUT = sim/uart_tb.vvp
VCD_OUT = sim/uart_sim.vcd
RTL_SRC = rtl/baud_gen.v rtl/uart_tx.v rtl/uart_rx.v rtl/uart_top.v
TB_SRC  = tb/tb_uart_top.v

.PHONY: all sim wave pyverify synth pnr openlane clean

all: pyverify

# Run Python cycle-accurate verification (no EDA tools required)
pyverify:
	python3 scripts/verify_uart_model.py

# Run Icarus Verilog simulation
sim:
	mkdir -p sim
	iverilog -g2001 -Wall -o $(SIM_OUT) $(RTL_SRC) $(TB_SRC)
	vvp $(SIM_OUT)

# View waveform in GTKWave
wave: sim
	gtkwave $(VCD_OUT) &

# Run Yosys synthesis (requires PDK_ROOT pointing to sky130A)
synth:
	yosys -s scripts/synth.ys

# Run OpenROAD Place & Route
pnr: synth
	openroad -exit scripts/pnr_flow.tcl

# Run full automated OpenLane RTL-to-GDSII flow
openlane:
	openlane openlane/config.json

clean:
	rm -rf sim/*.vvp reports/*.v reports/*.def reports/*.rpt
