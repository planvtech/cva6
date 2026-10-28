## Kria KR260
## DDR, clock and reset come from the PS (xilinx/xlnx_kr260_ps); the only
## device pins are the debug JTAG on PMOD1 (J2).

## JTAG: Digilent JTAG-HS2 6-pin header (1 TMS, 2 TDI, 3 TDO, 4 TCK, 5 GND,
## 6 VDD) on the PMOD1 row with pins 1, 3, 5, 7 (GND on 9, 3.3 V on 11)
set_property -dict { PACKAGE_PIN H12 IOSTANDARD LVCMOS33 } [get_ports { tms }];
set_property -dict { PACKAGE_PIN E10 IOSTANDARD LVCMOS33 } [get_ports { tdi }];
set_property -dict { PACKAGE_PIN D10 IOSTANDARD LVCMOS33 } [get_ports { tdo }];
set_property -dict { PACKAGE_PIN C11 IOSTANDARD LVCMOS33 } [get_ports { tck }];

# C11 is not a global clock pin; TCK is slow (<= 10 MHz)
set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets tck_IBUF]

set_max_delay -to   [get_ports { tdo } ] 20
set_max_delay -from [get_ports { tms } ] 20
set_max_delay -from [get_ports { tdi } ] 20
