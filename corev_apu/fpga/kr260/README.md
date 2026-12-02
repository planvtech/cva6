# CVA6 on the AMD Kria KR260

Everything needed to run software on CVA6 (`cv64a6_imafdc_sv39`) on the KR260 once the bitstream is built. On this board the Zynq UltraScale+ PS does what the SD card and the bootrom do on the Genesys 2: over JTAG it sets up the PS, programs the PL, loads the program into DDR, and passes the CVA6 console on to the board's USB UART.

The hardware build files are with the other boards' files: `../constraints/kr260.xdc`, `../src/kr260.svh`, `../xilinx/xlnx_kr260_ps/tcl/bd.tcl` (PS block design), `../src/bootrom/cv64a6_kr260.dts.in` and `../kr260.cfg` (OpenOCD).

## Layout

```
corev_apu/fpga/kr260/
├── Makefile            make, make run IMAGE=…, make boot, make hello-run
├── scripts/
│   ├── kr260_boot.tcl  boots everything (xsdb), optional image + FIT image
│   ├── kr260_ps.tcl    xsdb procs: JTAG boot, PMU firmware, psu_init, PL, EMIO GPIO, ELF check
│   └── diag_uart0.tcl  read-only check of the console bridge's PS UART0
├── bridge/             A53 console bridge: CVA6 UART <-> PS UART0 (EMIO) <-> PS UART1 (J4)
├── firmware/           fetch.sh for the AMD PMU firmware (pmufw.elf, not tracked)
└── sw/hello/           bare-metal hello world, the first test of a new bitstream
```

## Requirements

**Hardware**
- A KR260 with the J4 micro-USB cable to the host. J4 carries both the board's JTAG and the console: its 4-port FTDI chip shows up as several serial ports, and **USB interface 1** is the console (PS UART1). The `ttyUSB` number depends on the host, so use the stable name: `/dev/serial/by-id/usb-Xilinx_KR_Carrier_Card_<serial>-if01-port0`.
- One KR260 on the host. The scripts' JTAG server uses only cables named `Xilinx/SCK-KR` (the KR260 carrier's J4), so other cables, the HS2 included, are left alone. With two such boards connected, select one by serial number: `KR260_JTAG_FILTER=Xilinx/SCK-KR/<serial>` (the serial is shown by `jtag targets` in xsdb, e.g. `XFL1QVFE45JJA`).
- Optional, only for gdb: a Digilent JTAG-HS2 on PMOD1 (J2), see `../kr260.cfg`.

**Software**

| What | Used for | Notes |
|---|---|---|
| Vivado 2022.2 | `make fpga`, `xsdb` | The only version tested. Run `source <Vivado>/settings64.sh` first, so that `vivado` and `xsdb` are on `PATH` (or `make XSDB=<path>/xsdb …`). |
| KR260 board files | `make fpga` (`kr260_som`, `kr260_carrier`) | Not part of a default Vivado install. Install "Kria KR260 Robotics Starter Kit" from the Vivado board store (Tools → Vivado Store → Boards), or clone https://github.com/Xilinx/XilinxBoardStore and add its `boards` folder with `set_param board.repoPaths` (e.g. in `~/.Xilinx/Vivado/Vivado_init.tcl`). |
| Xilinx cable drivers | JTAG to the board | Linux: as root, `<Vivado>/data/xicom/cable_drivers/lin64/install_script/install_drivers/install_drivers`, then replug J4. Without them `xsdb` finds no target. |
| `riscv-none-elf-gcc` | `sw/hello`, ELF → binary | Taken from `$RISCV/bin` if `RISCV` is set (as for the rest of cva6), else from `PATH`. Tested with binutils 2.40. |
| Arm GNU Toolchain (`aarch64-none-elf-gcc`) | `bridge/` | From `PATH` (or `make CROSS=<prefix>`). Tested with 14.3.Rel1. |
| `curl`, internet access | `make firmware` | Downloads `pmufw.elf` from AMD's GitHub, then checks its sha256. |
| `picocom` (or any terminal program) | console | Needs access to the serial port: on most Linux systems, membership of the `dialout` group. |

## First time

```bash
cd <cva6>
make fpga BOARD=kr260                  # bitstream + psu_init.tcl in corev_apu/fpga/work-fpga
cd corev_apu/fpga/kr260
make                                   # bridge, PMU firmware, hello world
```

## Run

Open the console first (115200 8N1):

```bash
picocom -b 115200 --imap lfcrlf /dev/serial/by-id/usb-Xilinx_KR_Carrier_Card_*-if01-port0
```

| What | Command (in `corev_apu/fpga/kr260`) |
|---|---|
| Hello world (checks a new bitstream) | `make hello-run` |
| Any program | `make run IMAGE=<file.elf>` or `IMAGE=<file.bin>` |
| Linux (cva6-sdk `BOARD=kr260`) | `make run IMAGE=<sdk>/install64_kr260/fw_payload.bin FIT=<sdk>/install64_kr260/fitImage.itb` |
| Boot CVA6 without a program (then gdb) | `make boot` |
| Check the console bridge UART | `make diag-uart0` |

Without make: `xsdb scripts/kr260_boot.tcl [image [fit.itb]]`, from any folder.

**Programs for the PS load:**
- **ELF:** it must be a 64-bit RISC-V ELF with its entry point and first section at `0x8000_0000` (where the bootrom jumps). Every section, `.bss` included, must be inside DRAM (`0x8000_0000`–`0xFFFF_FFFF`), and load addresses must equal run addresses (no `AT(...)`). The script checks this, writes the raw image to `build/<name>.bin` with `riscv-none-elf-objcopy`, and loads that. The objcopy used is `$KR260_OBJCOPY`, else `$RISCV/bin/riscv-none-elf-objcopy` if `RISCV` is set, else `riscv-none-elf-objcopy` from `PATH`.
- **Binary:** a raw `.bin` is loaded as it is, at `0x8000_0000`.
- **FIT image:** a FIT image (second argument) is loaded at `0x9000_0000`, where the KR260 U-Boot's `bootm 0x90000000` expects it. The program must end below it.
- **Elsewhere in DRAM:** for an ELF linked at another address, use gdb `load` instead (below).

**Loaded by gdb over the HS2:** run `make boot` (or any `make run`) first, because CVA6's debug module stays in reset until CVA6 is released. OpenOCD can then start right away, and xsdb can keep running next to it (see below). Then:

```bash
openocd -f corev_apu/fpga/kr260.cfg
riscv-none-elf-gdb prog.elf -ex "target extended-remote :3333" -ex load -ex continue
```

**Other files:** the defaults are the files from the last FPGA build. To boot something else, set `KR260_BIT`, `KR260_PSU_INIT` (both from the same build) or `KR260_BRIDGE`.

## xsdb and OpenOCD at the same time

xsdb talks to the board through `hw_server`. A plain `connect` starts one that claims every JTAG cable it recognises, the Digilent HS2 included, and OpenOCD then fails with `LIBUSB_ERROR_BUSY`. The scripts here (`kr260_connect` in `scripts/kr260_ps.tcl`) instead start their own `hw_server` with a JTAG filter, so it opens only the J4 cable and the HS2 stays free for OpenOCD:

| Variable | Default | Meaning |
|---|---|---|
| `KR260_JTAG_FILTER` | `Xilinx/SCK-KR` | Cables `hw_server` may open: comma-separated `vendor/product[/serial]` prefixes, as `jtag targets` names them. Empty: all cables (the old behaviour). |
| `KR260_HW_SERVER` | `localhost:3121` | Where `hw_server` listens. |

- **Idle exit:** the `hw_server` started this way exits 30 s after the last xsdb disconnects, so it doesn't get in the way of the Vivado Hardware Manager later.
- **Already running:** if a `hw_server` is already running (for example from the Vivado Hardware Manager), the scripts use it and print a warning, because it probably holds the HS2 as well. Close it (or `pkill hw_server`) and run the script again.
- **Your own xsdb session:** start it with `source corev_apu/fpga/kr260/scripts/kr260_ps.tcl; kr260_connect` instead of `connect`.

## Boot order (`scripts/kr260_boot.tcl`)

1. Switch the PS to JTAG boot and reset it (no FSBL, ATF or U-Boot from the boot device runs).
2. Program the bitstream.
3. Load the PMU firmware and run `psu_init`: clocks (CVA6 clock = PS `pl_clk0`), DDR, UART0 on EMIO, HP0.
4. Hold CVA6 in reset (EMIO GPIO 78 low).
5. Start the console bridge on A53 #0, in DDR bank 0 at `0x1000_0000`.
6. Load the image at CVA6 `0x8000_0000` (PS `0x8_0000_0000`, DDR bank 1), and the FIT image at CVA6 `0x9000_0000` (PS `0x8_1000_0000`). Then check that the bridge still runs.
7. Release CVA6. The bootrom prints `Hello World!` and `KR260: booting from DRAM, first word: …`, then jumps to `0x8000_0000`.

CVA6 sees the 2 GiB of DDR bank 1 as `0x8000_0000`–`0xFFFF_FFFF`, and the PS sees the same memory at CVA6 address + `0x7_8000_0000`. The script computes the PS addresses from the CVA6 ones (`cva6_to_ps`) instead of hard-coding them. Past the end of bank 1 the DDR controller wraps into bank 0, where the bridge runs, so a wrong PS address would overwrite the bridge.

## Clock

The CVA6 clock is `1000 / CLK_PERIOD_NS` MHz from the PS IOPLL (1000 MHz), so only whole divisors give exact frequencies: 12 → 83.333 MHz, 11 → 90.909 MHz, 10 → 100 MHz. `CLK_PERIOD_NS` is set in the top-level `Makefile` for `BOARD=kr260` and is passed to the PS block design and the bootrom (device tree and UART). For `BOARD=kr260`, `scripts/run.tcl` stops the build when setup or hold timing fails (override with `KR260_IGNORE_TIMING=1`). After a change:

- **Bootrom:** `make -C corev_apu/fpga/src/bootrom BOARD=kr260 XLEN=64 clean` before `make fpga`, because the bootrom is not rebuilt by itself.
- **Hello world:** `make -C sw/hello clean all CLK_PERIOD_NS=<n>`, unless the new value is also the default in `sw/hello/Makefile`.
- **Linux:** the cva6-sdk device tree (`configs/kr260/cv64a6_imafdc_sv39.dts`: CPU and UART `clock-frequency`, `timebase-frequency` = half of it), then rebuild U-Boot, OpenSBI and the FIT image.

## Notes

- **The bridge must be the normal build.** `make -C bridge LOOPBACK=1` builds a test version that loops UART0 back without CVA6. `kr260_boot.tcl` refuses it.
- **If OpenOCD cannot open the HS2** (`LIBUSB_ERROR_BUSY`), an unfiltered `hw_server` holds it, usually one started by Vivado or by a plain xsdb `connect`: `pkill hw_server`. The bridge and CVA6 keep running.
- **The Vitis/SDK OpenOCD fails with old libusb entries in `LD_LIBRARY_PATH`** (for example from ISE): run it with `env -u LD_LIBRARY_PATH openocd …`.
- **Check the HS2 seating on J2 if gdb misbehaves.** A poor contact on TDI showed up as a scan chain that looks too long and `dtmcontrol is 0`.
