# MAC Architecture on FPGA

An 8-bit signed multiply-accumulate (MAC) unit written in Verilog, built in two versions and compared on a Xilinx Artix-7 FPGA (xc7a100t).

| Version | Multiplier | Adder | LUTs | CARRY4 | Logic levels | Fmax |
|---|---|---|---|---|---|---|
| V1 | Array | Ripple-carry | 151 | 22 | 14 | 104.3 MHz |
| V2 | Radix-4 Booth | Carry-lookahead | 130 | 4 | 10 | 108.9 MHz |

Both use 17 flip-flops. V2 is 14% smaller and 4.4% faster. Numbers are from Vivado out-of-context synthesis at 100 MHz; full reports are in [`synthesis_reports/fpga_v1_v2/`](synthesis_reports/fpga_v1_v2/).

## Design

- **Accumulator:** signed, synchronous reset, `valid_in` gating, and a sticky overflow flag that freezes the result until reset, so an overflowed value never propagates.
- **Parameterised:** `WIDTH` sets the operand width; the accumulator is `2*WIDTH` bits.
- **Verification:** a directed testbench per block, plus [`tb/tb_mac_v2_selfcheck.v`](tb/tb_mac_v2_selfcheck.v), which runs 338,149 checks (exhaustive adder tests plus 5,000 random MAC cycles against a behavioural reference model) with 0 failures.

## Layout

| Folder | Contents |
|---|---|
| `rtl/` | V1: array multiplier, ripple-carry adder, accumulator, `mac_top` |
| `rtl_v2/` | V2: Radix-4 Booth multiplier, carry-lookahead adder, `mac_top_v2` |
| `tb/` | Testbenches for every block and the self-checking MAC test |
| `fpga/vio/` | On-board test through a Vivado VIO core (`setup_mac_vio_in_project.tcl`, `hw_test_mac.tcl`) |
| `fpga/pinfinder/` | Helper design to discover the board's switch, button and clock pins |
| `scripts/` | Yosys synthesis scripts and the Vivado V1 vs V2 comparison (`compare_v1_v2.tcl`) |
| `docs/` | Week-by-week design notes and report tables |
| `MAC_Architecture_FPGA/` | Vivado project |

## Run the comparison

From the `scripts` folder:

```
vivado -mode batch -source compare_v1_v2.tcl
```
