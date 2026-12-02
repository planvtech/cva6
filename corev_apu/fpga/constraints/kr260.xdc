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

## From ariane.xdc, which is not read for this board: it also constrains the
## trst_n and DPTI (prog_*) ports, which the KR260 design does not have.

create_clock -period 100.000 -name tck -waveform {0.000 50.000} [get_ports tck]
set_input_jitter tck 1.000

# minimize routing delay
set_input_delay  -clock tck -clock_fall 5 [get_ports tdi    ]
set_input_delay  -clock tck -clock_fall 5 [get_ports tms    ]
set_output_delay -clock tck             5 [get_ports tdo    ]

set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_src/data_src_q_reg*/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_dst/data_dst_q_reg*/D] 20.000
set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_src/req_src_q_reg/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_dst/req_dst_q_reg/D] 20.000
set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_dst/ack_dst_q_reg/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_src/ack_src_q_reg/D] 20.000

# The other three directions of the two cdc_2phase crossings, which
# ariane.xdc leaves out (tck -> clk: request data and req toggle; clk -> tck:
# response ack). Unconstrained, Vivado times them as synchronous over the
# closest tck/clk_pl_0 edge pair: 20 ns apart at a 20 ns clock, but only 1 ns
# at 13 ns (tck edge at 1000 ns, clk edge at 1001 ns), which failed
# (WNS -2.4 ns). cdc_2phase holds the data stable until the req toggle has
# gone through the synchroniser, so a bounded datapath delay is enough.
set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_src/data_src_q_reg*/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_dst/data_dst_q_reg*/D] 20.000
set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_src/req_src_q_reg/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_req/i_dst/req_dst_q_reg/D] 20.000
set_max_delay -datapath_only -from [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_dst/ack_dst_q_reg/C] -to [get_pins i_dmi_jtag/i_dmi_cdc/i_cdc_resp/i_src/ack_src_q_reg/D] 20.000

# set multicycle path on reset, on the FPGA we do not care about the reset anyway
set_multicycle_path -from [get_pins {i_rstgen_main/i_rstgen_bypass/synch_regs_q_reg[3]/C}] 4
set_multicycle_path -hold -from [get_pins {i_rstgen_main/i_rstgen_bypass/synch_regs_q_reg[3]/C}] 3

# No DONT_TOUCH on i_cva6_rvfi, i_iti and i_encapsulator (ariane.xdc keeps
# them for the DPTI trace port): the KR260 has no DPTI, so the trace output
# is unused and Vivado may remove the chain. Kept, it held the worst paths
# at 100 MHz (FPU -> i_cva6_rvfi, WNS -3.3 ns).
