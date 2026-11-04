# MAC Architecture - EISLER-V4, XC7A100TCSG324-1, JTAG/VIO build
# Only hardware-verified pins (Half Adder project: Sum=U11, Carry=V11, both lit LEDs).

set_property -dict { PACKAGE_PIN U11 IOSTANDARD LVCMOS33 } [get_ports overflow_led]
set_property -dict { PACKAGE_PIN V11 IOSTANDARD LVCMOS33 } [get_ports heartbeat_led]

# CFGMCLK is nominally 65 MHz with +/-50% tolerance; constrain for the 97.5 MHz worst case.
create_clock -name cfgmclk -period 10.000 [get_pins u_startup/CFGMCLK]
create_generated_clock -name clk_mac -source [get_pins u_bufg_fast/O] -divide_by 2 [get_pins clk_div_reg/Q]

# LEDs are human-visible, not timed interfaces.
set_false_path -to [get_ports {overflow_led heartbeat_led}]
