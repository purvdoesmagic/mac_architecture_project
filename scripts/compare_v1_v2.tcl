# V1 (array multiplier + RCA) vs V2 (Radix-4 Booth + two-level CLA) MAC comparison
# on xc7a100tcsg324-1. Each core is placed and routed out-of-context with a 100 MHz
# clock; operand inputs and outputs are timed (0 ns external delay) so the full
# input -> multiplier -> adder -> accumulator path is measured.
# Run: vivado -mode batch -source compare_v1_v2.tcl   (from the scripts folder)

set root [file normalize [file dirname [info script]]/..]
set out  "$root/synthesis_reports/fpga_v1_v2"
file mkdir $out

set designs [list \
    V1 mac_top    [list $root/rtl/adder_rca.v $root/rtl/multiplier_array.v $root/rtl/accumulator.v $root/rtl/mac_top.v] \
    V2 mac_top_v2 [list $root/rtl_v2/adder_cla.v $root/rtl_v2/multiplier_booth.v $root/rtl_v2/accumulator_v2.v $root/rtl_v2/mac_top_v2.v]]

set summary [open "$out/summary.csv" w]
puts $summary "version,top,luts,ffs,carry4,wns_ns,critical_path_ns,fmax_mhz,logic_levels,total_power_w,dynamic_power_w,static_power_w"

foreach {ver top files} $designs {
    read_verilog $files
    synth_design -top $top -part xc7a100tcsg324-1 -mode out_of_context
    create_clock -name clk -period 10.000 [get_ports clk]
    set_input_delay  0 -clock clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay 0 -clock clk [get_ports -filter {DIRECTION == OUT}]
    opt_design; place_design; route_design

    report_utilization    -file $out/${ver}_utilization.rpt
    report_timing_summary -file $out/${ver}_timing.rpt
    report_power          -file $out/${ver}_power.rpt

    set luts [llength [get_cells -hier -filter {REF_NAME =~ LUT*}]]
    set ffs  [llength [get_cells -hier -filter {REF_NAME =~ FD*}]]
    set c4   [llength [get_cells -hier -filter {REF_NAME == CARRY4}]]
    set path [get_timing_paths -max_paths 1 -nworst 1 -setup]
    set wns  [get_property SLACK $path]
    set crit [format %.3f [expr {10.0 - $wns}]]
    set fmax [format %.1f [expr {1000.0 / $crit}]]
    set lvls [get_property LOGIC_LEVELS $path]
    set pwr  [report_power -return_string]
    set ptot NA; set pdyn NA; set psta NA
    regexp {Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)} $pwr -> ptot
    regexp {Dynamic \(W\)\s*\|\s*([0-9.]+)} $pwr -> pdyn
    regexp {Device Static \(W\)\s*\|\s*([0-9.]+)} $pwr -> psta
    puts $summary "$ver,$top,$luts,$ffs,$c4,$wns,$crit,$fmax,$lvls,$ptot,$pdyn,$psta"
    puts "RESULT $ver: LUT=$luts FF=$ffs CARRY4=$c4 WNS=$wns crit=${crit}ns Fmax=${fmax}MHz levels=$lvls P=$ptot W dyn=$pdyn static=$psta"
    close_design
}
close $summary
