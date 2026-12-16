
# File        : uart_top.sdc
# Description : Synopsys Design Constraints (SDC) for UART Transceiver
# Target Tech : SkyWater SKY130 (sky130_fd_sc_hd) / 50 MHz System Clock

set_units -time ns -capacitance pF

# 1. Primary System Clock (50 MHz -> 20.0 ns period, 50% duty cycle)
set CLK_PORT   "clk"
set CLK_PERIOD 20.0
create_clock -name sys_clk -period $CLK_PERIOD [get_ports $CLK_PORT]

# Clock modeling (jitter + skew budget + transition)
set_clock_uncertainty -setup 0.35 [get_clocks sys_clk]
set_clock_uncertainty -hold  0.15 [get_clocks sys_clk]
set_clock_transition         0.20 [get_clocks sys_clk]
set_clock_latency -source    0.50 [get_clocks sys_clk]

# 2. Synchronous Input & Output Delays (20% of clock period = 4.0 ns)
set SYNC_INPUTS [list loopback_en tx_start tx_data[*]]
set_input_delay  -clock sys_clk -max 4.0 [get_ports $SYNC_INPUTS]
set_input_delay  -clock sys_clk -min 1.0 [get_ports $SYNC_INPUTS]

set ALL_OUTPUTS [list tx tx_busy tx_done rx_data[*] rx_valid rx_busy rx_frame_err rx_parity_err]
set_output_delay -clock sys_clk -max 4.0 [get_ports $ALL_OUTPUTS]
set_output_delay -clock sys_clk -min 0.5 [get_ports $ALL_OUTPUTS]

# 3. Asynchronous Ports (Handled by 2-FF synchronizer / async reset tree)
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports rx]

# 4. Design Rule Constraints (DRC) & External Environment
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs]
set_load 0.0334 [all_outputs]
set_max_fanout 10 [current_design]
set_max_transition 0.75 [current_design]
