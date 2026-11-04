# Programs the pin finder and logs pin activity by package-pin name.
# Run:  vivado -mode batch -source read_pins.tcl -tclargs <seconds>
# While it runs: flip SW1..SW16 one at a time (~3 s apart), then press K1..K4.

set here [file normalize [file dirname [info script]]]
set secs [expr {[llength $argv] ? [lindex $argv 0] : 120}]
set impl "$here/PIN_FINDER/PIN_FINDER.runs/impl_1"

set names {}
set f [open "$here/pinmap.csv"]; gets $f
while {[gets $f line] >= 0} { lappend names [lindex [split $line ,] 1] }
close $f

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a100t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE "$impl/pin_finder_top.bit" $dev
set_property PROBES.FILE  "$impl/pin_finder_top.ltx" $dev
program_hw_devices $dev
refresh_hw_device $dev

set vio   [get_hw_vios -of_objects $dev]
set state [get_hw_probes -of_objects $vio -filter {NAME =~ "*s2*"}]
set act   [get_hw_probes -of_objects $vio -filter {NAME =~ "*act*"}]
set fast  [get_hw_probes -of_objects $vio -filter {NAME =~ "*fast*"}]
set clr   [get_hw_probes -of_objects $vio -filter {NAME =~ "*clear*"}]
foreach p [list $state $act $fast] { set_property INPUT_VALUE_RADIX BINARY $p }

# Binary strings are MSB first: character k is pin index (n-1-k).
proc bits {probe} { refresh_hw_vio [get_hw_vios -of_objects $probe]; return [string reverse [get_property INPUT_VALUE $probe]] }
proc high {s names} { set r {}; set i 0; foreach c [split $s ""] { if {$c eq "1"} { lappend r [lindex $names $i] }; incr i }; return $r }

after 1500
puts "FAST (oscillator-like) PINS: [high [bits $fast] $names]"
set prev [bits $state]
puts "IDLE-HIGH PINS: [high $prev $names]"

set t0 [clock milliseconds]
while {[clock milliseconds] - $t0 < $secs * 1000} {
    set now [bits $state]
    for {set i 0} {$i < [string length $now]} {incr i} {
        if {[string index $now $i] ne [string index $prev $i]} {
            puts [format "T+%6.1fs  %-4s -> %s" [expr {([clock milliseconds]-$t0)/1000.0}] [lindex $names $i] [string index $now $i]]
        }
    }
    set prev $now
    after 200
}
puts "PINS THAT EVER CHANGED: [high [bits $act] $names]"
