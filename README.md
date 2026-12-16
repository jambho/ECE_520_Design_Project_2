# ECE 520L Design Project Part 2: SPI Sensor SoC Integration

| | |
|---|---|
| **Course** | ECE 520/L System-on-Chip Design Lab, Fall 2026 |
| **Author** | Jamal Bhola |
| **Vivado project** | [`spi_ctrl_soc_jb/spi_ctrl_soc_jb.xpr`](spi_ctrl_soc_jb/spi_ctrl_soc_jb.xpr) |
| **Custom IP** | [`ip_repo/spi_controller_1_0`](ip_repo/spi_controller_1_0) |
| **Vitis workspace** | [`spi_ctrl_soc_jb_Vitis/`](spi_ctrl_soc_jb_Vitis) (platform `spi_ctrl_plat`, application `spi_ctrl_app`) |
| **Tools** | Vivado 2023.2, Vitis 2023.2 |
| **Hardware** | Digilent Zybo Z7-10 (`xc7z010clg400-1`) with a Digilent PMOD ALS on header JA |

## Overview

This lab turns the SPI master from Design Project Part 1 into a complete hardware/software system:

1. The verified `spi_master` is wrapped in a custom **AXI4-Lite peripheral** (`spi_controller_v1.0`) with seven memory-mapped registers.
2. The IP is packaged and placed in a Vivado **block design** with the Zynq-7000 PS, connected through an AXI interconnect at base address `0x43C0_0000`. Its four SPI pins go to PMOD header **JA**.
3. A **Vitis** bare-metal C application drives the IP through its registers and reads the **PMOD ALS**. The ALS is a Vishay TEMT6000 phototransistor feeding a TI **ADC081S021** 8-bit SPI ADC. The application presents a keyboard menu over the UART.

The ADC returns a 16-bit frame in which the 8-bit light reading sits in bits [12:5], so software extracts it with `light = (RX_DATA >> 5) & 0xFF`.

## Design Summary

### Block design

![Vivado block design](Figures/image.png)

| Block | Configuration |
|---|---|
| `processing_system7_0` | Zynq PS with Zybo Z7-10 board preset. **FCLK_CLK0 = 50 MHz** clocks all PL logic. Its M_AXI_GP0 master drives the interconnect. |
| `ps7_0_axi_periph` | AXI Interconnect, 1 master to 1 slave |
| `rst_ps7_0_50M` | Processor System Reset. Generates `peripheral_aresetn` and `interconnect_aresetn` from `FCLK_RESET0_N`. |
| `spi_controller_0` | Custom AXI-Lite SPI Controller IP. `sclk`, `cs_n`, `mosi` and `miso` are made external and renamed to match the XDC. |

**Address map:** `spi_controller_0/S00_AXI` at **`0x43C0_0000`**, range **64K**.

**Pin constraints** ([`spi_als.xdc`](spi_ctrl_soc_jb/spi_ctrl_soc_jb.srcs/constrs_1/new/spi_als.xdc), all LVCMOS33):

| Port | Pin | PMOD JA | PMOD ALS signal |
|---|---|---|---|
| `cs_n` | N15 | 1 | CS |
| `mosi` | L14 | 2 | NC (the ADC has no data input) |
| `miso` | K16 | 3 | SDO |
| `sclk` | K14 | 4 | SCK |

### Custom IP architecture

![SPI Controller IP architecture: AXI write logic, control registers, read mux, status latch and spi_master, connected to the Zynq PS and the PMOD ALS](Figures/spi_controller_ip_architecture.drawio.svg)

*Figure: SPI Controller IP block diagram. Source: [`Figures/spi_controller_ip_architecture.drawio.svg`](Figures/spi_controller_ip_architecture.drawio.svg) (editable in draw.io).*

- **`spi_controller_v1_0.v`** is the top-level wrapper. It adds the `sclk`, `cs_n`, `mosi` and `miso` ports and passes them through to the register block.
- **`spi_controller_v1_0_S00_AXI.v`** is the Vivado-generated AXI4-Lite slave template (7 registers), with the user logic added. It instantiates `spi_master`, whose clock is `S_AXI_ACLK`.
- **`spi_master.v` + 4 submodules** are copied unchanged from Part 1 (the files are byte-identical).

### Register map

| Offset | Register | Bits | Access | Reset | Implementation |
|---|---|---|---|---|---|
| `0x00` | FPGA_REV_REG | [31:0] | RO | `0x5200_AAAA` | Constant in the read mux. Writes are ignored. |
| `0x04` | SW_RST_REG | [0] SW_RST | WO | 0 | Writing 1 produces a one-cycle `sw_rst` pulse. Always reads 0. |
| `0x08` | SPI_CTRL_REG | [1] SPI_EN, [0] START | RW / WO | 0 | `spi_en` follows bit 1. Writing 1 to bit 0 produces a one-cycle `start` pulse, and the bit reads back as 0. |
| `0x0C` | SPI_STATUS_REG | [1] DONE, [0] BUSY | RO | 0 | BUSY is live from `spi_master`. DONE is `done_latched` and clears when this register is read. |
| `0x10` | SPI_TX_REG | [15:0] | RW | 0 | Drives `tx_data`. |
| `0x14` | SPI_RX_REG | [15:0] | RO | 0 | `rx_data_latched`, captured on `done`. |
| `0x18` | SPI_CLK_DIV_REG | [7:0] | RW | 0 | Drives `clk_div`. SCLK = 50 MHz / (2 × (CLK_DIV + 1)). |

All reserved bits are built from constant zeros in the read mux, so they always read 0, whatever was written.

### Design decisions

- **Configuration is copied from `slv_reg` into dedicated registers.** `spi_en`, `clk_div` and `tx_data` are registered copies of `slv_reg2[1]`, `slv_reg6[7:0]` and `slv_reg4[15:0]`. The read mux returns these internal signals rather than the raw `slv_reg`s, so read-back always shows the values the SPI master is actually using.
- **Self-clearing START and SW_RST.** On the edge after a write of 1, `start` (or `sw_rst`) copies the bit and the bit clears itself, so the pulse lasts exactly one `S_AXI_ACLK` cycle. `spi_en` is copied on that same edge. A single write of `0x3` (SPI_EN = 1, START = 1) therefore presents `start` and `spi_en` to the FSM together and starts a transfer.
- **Software reset scope.** `spi_rst_n = S_AXI_ARESETN & ~sw_rst` resets only `spi_master`, `done_latched` and `rx_data_latched`. The AXI interface logic and the configuration registers (SPI_EN, CLK_DIV, TX_DATA) keep their values, as the spec requires.
- **DONE latch with set priority.** A separate `always` block sets `done_latched` and captures `rx_data_wire` into `rx_data_latched` when `done` pulses. It clears `done_latched` when `slv_reg_rden` is high and the read address selects register 3. If `done` and the status read happen in the same cycle, the set wins, so a completion is never lost. This works because of the Part 1 decision to assert `latch_rx` one cycle before `done`: `rx_data_wire` already holds the new frame when `done` is high.
- **Read-only registers ignore writes.** The write `case` holds `slv_reg0`, `slv_reg3` and `slv_reg5`.

### Software (`spi_ctrl_app/src/helloworld.c`)

The application uses the register `#define`s the handout requires (base `0x43C00000`), and the menu shows the author's name. At startup it checks FPGA_REV_REG against the expected value and sets CLK_DIV to `0x18` (1 MHz). It then loops forever on UART input:

| Key | Action |
|---|---|
| `1` | Single read. Writes `0x0000` to SPI_TX_REG, then sets START while **keeping the current SPI_EN**. Polls with a timeout, then prints SPI_RX_REG and the 8-bit light level. With SPI_EN = 0 it prints a timeout message. |
| `2` | Enable: writes SPI_EN = 1 and prints SPI_CTRL_REG. |
| `3` | Disable: clears SPI_EN and prints SPI_CTRL_REG. |
| `4` | Prints all seven registers with names and offsets, the decoded fields (SPI_EN, DONE, BUSY, SCLK frequency) and the current light level. |
| `5` | Prompts for CLK_DIV in hex (accepts an optional `0x` prefix and backspace). Rejects values outside `0x06`–`0x18`, writes the register, reads it back to confirm, and prints the resulting SCLK. |
| `6` | Takes 16 reads about 100 ms apart, then prints min, average (to two decimal places) and max. |
| `h` | Shows the menu, including the author's name. |
| `r` | Writes SW_RST = 1 and prints STATUS and RX to show they were cleared. |

Software design decisions:

- **Poll DONE, not only BUSY.** If SPI_EN = 0, the transfer never starts and BUSY never rises. A loop waiting for BUSY to clear would exit at once and return stale data. The driver instead polls SPI_STATUS_REG until DONE = 1, with a limit of 100,000 polls. DONE = 1 implies BUSY = 0, so this still meets the requirement to wait for BUSY to clear, and the SPI_EN = 0 case reports a timeout as required.
- **Clear stale DONE first.** `Spi_Read()` reads SPI_STATUS_REG once before starting, so a DONE left over from an earlier transfer cannot end the next poll early.

## Verification and Results

### AXI-Lite testbench (`tb_spi_controller_v1_0`)

[`tb_spi_controller_v1_0.v`](ip_repo/spi_controller_1_0/hdl/tb_spi_controller_v1_0.v) is a self-checking Verilog testbench, added to the IP packager project. It drives the AXI4-Lite channels with `axi_write` and `axi_read` tasks, and it models the ADC by shifting a known 16-bit frame onto `miso` on each SCLK falling edge while `cs_n` is low. The checks run with CLK_DIV = 6, the fastest setting the ADC allows.

| Handout requirement | Testbench section | Result |
|---|---|---|
| Read FPGA_REV_REG | *Reset values and FPGA_REV_REG*: reads `0x5200AAAA`; every register reads its reset value; `cs_n` and `sclk` idle high | ✅ |
| Write `0x06` to CLK_DIV and read it back | *CLK_DIV write and read back*: `0x00000006` | ✅ |
| TX = 0, CTRL = `0x3` → BUSY = 1 | *Start a transfer*: STATUS = `0x00000001` | ✅ |
| Known MISO pattern; wait for BUSY to clear; RX matches | *Poll BUSY, then read RX*: RX = `0x00001940`, ADC result **202** | ✅ |
| SPI_EN = 0 + START → no transfer | *SPI_EN = 0 blocks START*: STATUS = 0, `cs_n` stays high, no `cs_n` falling edge | ✅ |
| DONE = 1 on the first read, 0 on the second | *DONE clears on read*: `0x2` then `0x0`, RX = `0x0FE0` (second pattern) | ✅ |
| START reads back as 0 | *START reads back as 0*: CTRL = `0x00000002` after writing `0x3` | ✅ |
| SW_RST clears DONE and RX but keeps CLK_DIV and SPI_EN | *Software reset*: STATUS = 0, RX = 0, CLK_DIV = 6, CTRL = `0x2`, SW_RST reads 0 | ✅ |
| Reserved bits read as 0 | *Reserved bits read as 0*: writes `0xFFFFFFFF` to every register and checks each read-back (TX → `0x0000FFFF`, CLK_DIV → `0x000000FF`, RO registers unchanged) | ✅ |

**Result: 36 checks, 0 errors** (Vivado 2023.2 XSIM). Excerpt from `simulate.log`:

```
--- Poll BUSY, then read RX ---
[5570 ns] AXI READ addr=0x0c data=0x00000001
[5650 ns] AXI READ addr=0x0c data=0x00000002
[5650 ns] PASS: BUSY cleared
[5650 ns] PASS: DONE set on the read that saw BUSY = 0
[5730 ns] AXI READ addr=0x14 data=0x00001940
    PASS
    ADC result = 202
...
==== AXI simulation finished: 0 error(s) ====
```

The SPI datapath inside the IP is the Part 1 `spi_master`, which has its own five passing testbenches (87 checks, 0 errors). See the Part 1 README.

### Implementation results

Synthesis, implementation and bitstream generation finished without errors (`spi_ctrl_bd_jb_wrapper.bit`). The hardware was exported as [`spi_ctrl_bd_jb_wrapper.xsa`](spi_ctrl_soc_jb/spi_ctrl_bd_jb_wrapper.xsa), and the Vitis platform and application build (`spi_ctrl_app.elf`).

#### Resource utilization: full design, post-placement

From `impl_1/spi_ctrl_bd_jb_wrapper_utilization_placed.rpt`. Most of this logic is the AXI interconnect and protocol converter, not the SPI controller.

| Resource | Used | Available | Util % |
|---|---|---|---|
| Slice LUTs | 432 | 17,600 | 2.45 % |
| ↳ LUT as logic | 385 | 17,600 | 2.19 % |
| ↳ LUT as shift register | 47 | 6,000 | 0.78 % |
| Slice registers (FF) | 608 | 35,200 | 1.73 % |
| Slices | 191 | 4,400 | 4.34 % |
| Block RAM | 0 | 60 | 0 % |
| DSP48 | 0 | 80 | 0 % |
| Bonded IOB (PL) | 4 | 100 | 4.00 % |
| BUFG | 1 | 32 | 3.13 % |
| PS7 | 1 | 1 | 100 % |

#### Resource utilization: SPI Controller IP only, post-synthesis

From `spi_ctrl_bd_jb_spi_controller_0_0_synth_1/…_utilization_synth.rpt`:

| Resource | Used | Util % |
|---|---|---|
| Slice LUTs | 81 | 0.46 % |
| Slice registers (FF) | 175 | 0.50 % |
| BRAM / DSP | 0 / 0 | 0 % |

#### Timing summary: post-route

From `impl_1/spi_ctrl_bd_jb_wrapper_timing_summary_routed.rpt`. Clock `clk_fpga_0`: 20.000 ns (50 MHz).

| Metric | Value | Failing endpoints |
|---|---|---|
| Worst negative slack (setup) | **+13.564 ns** | 0 / 1,389 |
| Worst hold slack | **+0.038 ns** | 0 / 1,389 |
| Worst pulse-width slack | **+9.020 ns** | 0 / 660 |

**All user-specified timing constraints are met.** All 1,086 routable nets are fully routed, with 0 routing errors. The post-route DRC report has 0 violations. Estimated on-chip power is 1.519 W (1.402 W dynamic, almost all in the PS7), at a junction temperature of 42.5 °C.

### Hardware test

The bitstream and `spi_ctrl_app.elf` were built for the Zybo Z7-10 with the PMOD ALS on JA. The menu covers every required command (`1`–`6`, `h`, `r`). The SCLK range is limited in software to CLK_DIV `0x06`–`0x18`, which is 3.571 MHz to 1.000 MHz, inside the ADC081S021's 1–4 MHz range.

## Known Issues or Limitations

- **The handout gives two values for FPGA_REV.** The register map (§3.1) gives the FPGA_REV_REG value as `0x5200_AAAA`, but the testbench list (§4) says to confirm `0x5200_0006`. Hardware can return only one value. This design follows the register map, and uses `0x5200_AAAA` in the RTL read mux, the testbench and the C program (`FPGA_REV_EXPECTED`). If `0x5200_0006` is wanted, all three must change together.
- **Key `1` polls DONE rather than BUSY.** This is a deliberate change from the handout's wording ("poll BUSY until it is clear"). The wording alone cannot detect the SPI_EN = 0 timeout case. See *Software design decisions* above.
- **Reading SPI_STATUS_REG clears DONE.** This follows the spec, but any status read, including the register dump on key `4`, consumes a pending DONE. The menu never reads the status between starting a transfer and polling it, so this does not affect normal use.
- **No I/O timing constraints on the SPI pins.** The methodology report flags 4 × **TIMING-18** warnings: no `set_input_delay` on `miso` and no `set_output_delay` on `sclk`, `cs_n` and `mosi`. These paths are therefore not timed. In practice this is harmless: all four signals come from or go to registers clocked at 50 MHz, and SCLK runs at ≤ 3.57 MHz, so each signal has at least 140 ns to settle.
- **MISO is not synchronized.** `miso` is sampled directly by the shift register in the `S_AXI_ACLK` domain. This is safe here because the ADC changes SDO after the SCLK falling edge, half an SCLK period before the sampling edge. It would not suit a slave whose output is truly asynchronous.
- **Polling, no interrupts.** The IP has no interrupt output, so software must poll SPI_STATUS_REG. The timeout is a poll count (100,000 reads), not a fixed time.
- **The reset CLK_DIV value is out of range for the ADC.** After a PL reset, CLK_DIV = 0, which gives a 25 MHz SCLK, beyond the ADC's maximum. The application writes `0x18` at startup, before any transfer. Software that skips this step would read invalid data.
- **Minor terminal formatting.** The menu's name line ends in `\n` only (no `\r`), and the key `6` header prints the period as `100 period` without a unit. Both are cosmetic.
- **Submission items not yet in this repository.** The handout requires the following, which are not yet here:
  - a copy of `tb_spi_controller_v1_0.v` in the repository's top-level directory (it currently exists only in `ip_repo/spi_controller_1_0/hdl/`);
  - the labeled AXI-Lite simulation waveform screenshot;
  - labeled serial-terminal screenshots for each menu command.

## References

1. Course handout: *ECE 520/L Design Project Part 2: SPI Sensor SoC Integration* (A. Nanas, Fall 2026). [`ece520L_fall26_design_project_part2_spi_sensor_soc_integration.pdf`](ece520L_fall26_design_project_part2_spi_sensor_soc_integration.pdf)
2. Course handout: *ECE 520/L Design Project Part 1: SPI Master* (A. Nanas, Fall 2026)
3. Digilent, *Zybo Z7 Product Page*: https://digilent.com/shop/zybo-z7-zynq-7000-arm-fpga-soc-development-board
4. Digilent, *Zybo Z7 Reference Manual*: https://digilent.com/reference/programmable-logic/zybo-z7/reference-manual
5. Digilent, *Zybo Z7 master XDC* (digilent-xdc repository): https://github.com/Digilent/digilent-xdc
6. Digilent, *PMOD ALS Reference Manual*: https://digilent.com/reference/pmod/pmodals/reference-manual
7. Texas Instruments, *ADC081S021 Datasheet*: https://www.ti.com/lit/ds/symlink/adc081s021.pdf
8. Vishay, *TEMT6000X01 Ambient Light Sensor Datasheet*: https://www.vishay.com/docs/81579/temt6000.pdf
9. AMD, *Vivado Design Suite User Guide: Creating and Packaging Custom IP* (UG1118), "Creating a New AXI4 Peripheral": https://docs.amd.com/r/2023.1-English/ug1118-vivado-creating-packaging-custom-ip/Creating-a-New-AXI4-Peripheral
10. Arm, *AMBA AXI and ACE Protocol Specification* (AXI4-Lite)
11. Analog Devices, *Introduction to SPI Interface*: https://www.analog.com/en/resources/analog-dialogue/articles/introduction-to-spi-interface.html
12. `SPI_Design_Project_Implementation_Guide.md`: project notes covering the register implementation, the self-clearing pulse timing, the handout discrepancies and the menu requirements.
