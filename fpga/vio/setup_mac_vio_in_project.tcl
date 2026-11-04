# Run INSIDE the open MAC_Architecture_FPGA project (Vivado GUI Tcl console):
#   source C:/Users/purvd/OneDrive/Desktop/mac_architecture_project/fpga/vio/setup_mac_vio_in_project.tcl
#
# Adds the JTAG/VIO board top (mac_vio_top) to the current project, runs
# synthesis -> implementation -> bitstream, and checks timing/DRC/routing.
# The MAC RTL and the switch/LED top (mac_eisler_a7_top + constrs_1) are kept unchanged;
# switching back later is two commands (printed at the end).
# Safe to run more than once.

set vio_dir [file normalize [file dirname [info script]]]
set proj    [current_project]
puts "== Project: [get_property NAME $proj]  part: [get_property PART $proj]"
if {[get_property PART $proj] ne "xc7a100tcsg324-1"} { error "Expected part xc7a100tcsg324-1" }

# Close any open synthesized/implemented design so runs can be reset.
while {[llength [get_designs -quiet]]} { current_design [lindex [get_designs] 0]; close_design }

# 1. Sources: board-level VIO top (by reference, not copied).
set top_file "$vio_dir/mac_vio_top.v"
if {[llength [get_files -quiet -of_objects [get_filesets sources_1] $top_file]] == 0} {
    add_files -norecurse -fileset sources_1 $top_file
}

# 2. VIO IP core.
if {[llength [get_ips -quiet vio_mac]] == 0} {
    create_ip -name vio -vendor xilinx.com -library ip -module_name vio_mac
}
set_property -dict [list \
    CONFIG.C_NUM_PROBE_IN 2   CONFIG.C_NUM_PROBE_OUT 4 \
    CONFIG.C_PROBE_IN0_WIDTH 16  CONFIG.C_PROBE_IN1_WIDTH 1 \
    CONFIG.C_PROBE_OUT0_WIDTH 8  CONFIG.C_PROBE_OUT1_WIDTH 8 \
    CONFIG.C_PROBE_OUT2_WIDTH 1  CONFIG.C_PROBE_OUT3_WIDTH 1 \
    CONFIG.C_EN_PROBE_IN_ACTIVITY 0] [get_ips vio_mac]
generate_target all [get_ips vio_mac]

# 3. Separate constraint set, so the switch/LED XDC in constrs_1 stays untouched.
if {[llength [get_filesets -quiet constrs_vio]] == 0} { create_fileset -constrset constrs_vio }
set xdc_file "$vio_dir/mac_vio.xdc"
if {[llength [get_files -quiet -of_objects [get_filesets constrs_vio] $xdc_file]] == 0} {
    add_files -norecurse -fileset constrs_vio $xdc_file
}
set_property target_constrs_file $xdc_file [get_filesets constrs_vio]
set_property constrset constrs_vio [get_runs synth_1]

# Short implementation run name: Vivado's debug-core insertion fails if the run's
# .Xil temp path exceeds 146 chars, and impl_1 in this OneDrive path sits at exactly 146.
if {[llength [get_runs -quiet imp]] == 0} {
    create_run imp -parent_run synth_1 -flow [get_property FLOW [get_runs impl_1]] \
        -strategy [get_property STRATEGY [get_runs impl_1]]
}
set_property constrset constrs_vio [get_runs imp]
current_run -implementation [get_runs imp]

# 4. Top module.
set_property top mac_vio_top [get_filesets sources_1]
update_compile_order -fileset sources_1

# 5. Synthesis.
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { error "Synthesis failed - see Messages / synth_1 log" }

# 6. Implementation + bitstream.
reset_run imp
launch_runs imp -to_step write_bitstream -jobs 4
wait_on_run imp
if {[get_property PROGRESS [get_runs imp]] ne "100%"} { error "Implementation failed - see Messages / imp log" }

# 7. Sign-off checks.
open_run imp
set rpt "[get_property DIRECTORY $proj]/reports_vio"
file mkdir $rpt
report_timing_summary -file $rpt/timing_summary.rpt
report_drc            -file $rpt/drc.rpt
report_utilization    -file $rpt/utilization.rpt
report_io             -file $rpt/io.rpt
report_route_status   -file $rpt/route_status.rpt

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
set drc_err [llength [get_drc_violations -quiet -filter {SEVERITY == "Error" || SEVERITY == "Critical Warning"}]]
set unrouted [llength [get_nets -quiet -hier -filter {ROUTE_STATUS == UNROUTED || ROUTE_STATUS == CONFLICTS}]]
set bit [glob -nocomplain [get_property DIRECTORY [get_runs imp]]/mac_vio_top.bit]

puts ""
puts "================ MAC VIO BUILD SUMMARY ================"
puts "Setup WNS  : $wns ns"
puts "Hold  WHS  : $whs ns"
puts "DRC errors / critical warnings : $drc_err"
puts "Unrouted / conflicting nets    : $unrouted"
puts "Bitstream  : $bit"
puts "Reports    : $rpt"
if {$wns < 0 || $whs < 0 || $drc_err > 0 || $unrouted > 0 || $bit eq ""} {
    error "SIGN-OFF FAILED - see the summary above"
}
puts "RESULT     : PASS - ready to program. With the board connected run:"
puts "  source $vio_dir/hw_test_mac.tcl"
puts ""
puts "To return to the switch/LED design once the real EISLER-V4 pinout is in constrs_1:"
puts "  set_property top mac_eisler_a7_top \[get_filesets sources_1\]"
puts "  set_property constrset constrs_1 \[get_runs synth_1\]; current_run -implementation \[get_runs impl_1\]"
puts "======================================================="
