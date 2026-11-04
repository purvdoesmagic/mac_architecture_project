# MAC Architecture - EISLER-V4
# FPGA: XC7A100TCSG324-1

# I/O standards
set_property IOSTANDARD LVCMOS33 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports {btn[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]
set_property IOSTANDARD LVCMOS33 [get_ports overflow_led]

# Clock definition - 100 MHz
# Physical clock pin LOC must be added after board verification.
create_clock -name sys_clk -period 10.000 [get_ports clk]