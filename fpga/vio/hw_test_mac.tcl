# Programs the EISLER-V4 with the MAC VIO bitstream and runs an automatic
# hardware test. Run in the Vivado Tcl console with the MAC_Architecture_FPGA
# project open (after setup_mac_vio_in_project.tcl passed):
#   source C:/Users/purvd/OneDrive/Desktop/mac_architecture_project/fpga/vio/hw_test_mac.tcl
# Expected values below come from an RTL simulation of mac_top_v2.

set impl [get_property DIRECTORY [get_runs imp]]
set bit  "$impl/mac_vio_top.bit"
set ltx  "$impl/mac_vio_top.ltx"
foreach f [list $bit $ltx] { if {![file exists $f]} { error "Missing $f - run setup_mac_vio_in_project.tcl first" } }

# ---- Connect to the board ----
open_hw_manager
if {[llength [get_hw_servers -quiet]] == 0} { connect_hw_server -allow_non_jtag }
set targets [get_hw_targets -quiet]
if {[llength $targets] == 0} {
    error "No board found. Check: USB cable in the board's JTAG/USB port, power switch SW17 ON, then run again."
}
catch {close_hw_target}
open_hw_target [lindex $targets 0]
set dev [lindex [get_hw_devices -quiet xc7a100t*] 0]
if {$dev eq ""} { error "JTAG sees [get_hw_devices] but no xc7a100t device" }
current_hw_device $dev
set_property PROGRAM.FILE    $bit $dev
set_property PROBES.FILE     $ltx $dev
set_property FULL_PROBES.FILE $ltx $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "== Programmed $dev with $bit"

# ---- VIO access ----
set vio [lindex [get_hw_vios -of_objects $dev] 0]
if {$vio eq ""} { error "No VIO core found in the programmed device" }
proc probe {vio name} {
    foreach p [get_hw_probes -of_objects $vio] {
        if {[regexp "^${name}(\\\[.*\\\])?\$" [get_property NAME $p]]} { return $p }
    }
    error "VIO probe '$name' not found"
}
set pA   [probe $vio a]
set pB   [probe $vio b]
set pV   [probe $vio valid_level]
set pR   [probe $vio rst]
set pAcc [probe $vio acc_value]
set pOvf [probe $vio overflow_status]
set_property OUTPUT_VALUE_RADIX HEX $pA
set_property OUTPUT_VALUE_RADIX HEX $pB
set_property INPUT_VALUE_RADIX  HEX $pAcc

proc wr {p v} { set_property OUTPUT_VALUE $v $p; commit_hw_vio $p; after 20 }
proc set_ab {a b} {
    global pA pB
    wr $pA [format %02X [expr {$a & 0xFF}]]
    wr $pB [format %02X [expr {$b & 0xFF}]]
}
proc mac_pulse {} { global pV; wr $pV 1; wr $pV 0 }
proc mac_reset {} { global pR; wr $pR 1; wr $pR 0 }
proc read_acc {} {
    global vio pAcc pOvf
    after 20
    refresh_hw_vio $vio
    scan [get_property INPUT_VALUE $pAcc] %x v
    if {$v >= 32768} { incr v -65536 }
    return [list $v [expr {[get_property INPUT_VALUE $pOvf] + 0}]]
}

set fails 0
proc check {name exp_acc exp_ovf} {
    global fails
    lassign [read_acc] acc ovf
    set ok [expr {$acc == $exp_acc && $ovf == $exp_ovf}]
    if {!$ok} { incr fails }
    puts [format "%-30s ACC=%6d OVF=%d   expected ACC=%6d OVF=%d   %s" $name $acc $ovf $exp_acc $exp_ovf [expr {$ok ? "PASS" : "FAIL"}]]
}

# ---- Test sequence (same as RTL simulation) ----
wr $pV 0
mac_reset;                          check "Reset"                       0 0
set_ab 3 4;       mac_pulse;        check "3 x 4"                      12 0
                  mac_pulse;        check "3 x 4 again (accumulate)"   24 0
set_ab -3 4;      mac_pulse;        check "-3 x 4 (signed)"            12 0
set_ab -128 -128; mac_pulse;        check "-128 x -128"             16396 0
                  mac_pulse;        check "-128 x -128 -> overflow" 16396 1
set_ab 1 1;       mac_pulse;        check "1 x 1 while overflowed"  16396 1
mac_reset;                          check "Reset after overflow"        0 0
set_ab -100 100;  mac_pulse; mac_pulse; mac_pulse; mac_pulse
                                    check "4 x (-100 x 100) -> neg ovf" -30000 1
mac_reset;        set_ab 0 0

puts ""
if {$fails == 0} {
    puts "HARDWARE TEST: ALL 9 CHECKS PASSED - MAC verified on the EISLER-V4."
} else {
    puts "HARDWARE TEST: $fails CHECK(S) FAILED"
}
puts "LEDs: U11 = overflow flag (lit during the overflow steps), V11 = heartbeat (blinks ~1 Hz)."
puts "Manual use: Hardware Manager > hw_vios > hw_vio_1, set a/b (hex), toggle valid_level 0->1, read acc_value."
