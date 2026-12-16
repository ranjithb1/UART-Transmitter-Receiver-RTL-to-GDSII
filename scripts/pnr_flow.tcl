#=============================================================================
# OpenROAD RTL-to-GDSII Physical Implementation & Sign-off Script
# Target: uart_top on SkyWater SKY130 (sky130_fd_sc_hd)
# Stages: Floorplan -> PDN -> Placement -> CTS -> Routing -> STA/Area/Power
#=============================================================================

set pdk_root $::env(PDK_ROOT)
set tech_lef "$pdk_root/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef"
set sc_lef   "$pdk_root/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef"
set lib_tt   "$pdk_root/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib"

read_lef $tech_lef
read_lef $sc_lef
read_liberty $lib_tt
read_verilog reports/uart_top_synth.v
link_design uart_top
read_sdc constraints/uart_top.sdc

# 1. Floorplanning (45% core utilization, 1:1 aspect ratio, 10 um core margins)
initialize_floorplan -utilization 45 -aspect_ratio 1.0 -core_space 10.0 -site unithd
make_tracks

# 2. Tapcell / Welltie & IO Pin Placement
tapcell -distance 14 -tapcell_master sky130_fd_sc_hd__tapvpwrvgnd_1 -endcap_master sky130_fd_sc_hd__decap_3
place_pins -hor_layers met3 -ver_layers met2

# 3. Global & Detailed Placement (Timing-driven)
global_placement -timing_driven -density 0.55
estimate_parasitics -placement
repair_design
detailed_placement
check_placement -verbose

# 4. Clock Tree Synthesis (CTS)
clock_tree_synthesis -root_buf sky130_fd_sc_hd__clkbuf_4 -buf_list "sky130_fd_sc_hd__clkbuf_2 sky130_fd_sc_hd__clkbuf_4 sky130_fd_sc_hd__clkbuf_8"
set_propagated_clock [all_clocks]
repair_clock_nets
repair_timing -setup -hold
detailed_placement

# 5. Global & Detailed Routing
set_routing_layers -signal met1-met4 -clock met2-met4
global_route -congestion_iterations 50 -allow_congestion
detailed_route -output_drc reports/uart_top_drc.rpt -output_maze reports/maze.log

# 6. Filler Cell Insertion & Parasitic Extraction
filler_placement "sky130_fd_sc_hd__fill_1 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_8"
estimate_parasitics -global_routing

# 7. Sign-off Reports: Timing, Area, Power
report_checks -path_delay max -fields {slew cap input_pins nets fanout} -digits 3 > reports/timing_setup.rpt
report_checks -path_delay min -fields {slew cap input_pins nets fanout} -digits 3 > reports/timing_hold.rpt
report_tns  > reports/timing_summary.rpt
report_wns >> reports/timing_summary.rpt
report_design_area > reports/area.rpt
report_power -corner tt_025C_1v80 > reports/power.rpt

# 8. Export Routed DEF & Post-Route Netlist (ready for Magic/KLayout GDSII stream-out)
write_def     reports/uart_top_routed.def
write_verilog reports/uart_top_postroute.v
puts "OpenROAD PnR flow completed successfully."
