/******************************************************************************
* Copyright (C) 2023 Advanced Micro Devices, Inc. All Rights Reserved.
* SPDX-License-Identifier: MIT
******************************************************************************/
/*
 * helloworld.c: simple test application
 *
 * This application configures UART 16550 to baud rate 9600.
 * PS7 UART (Zynq) is not initialized by this application, since
 * bootrom/bsp configures it to baud rate 115200
 *
 * ------------------------------------------------
 * | UART TYPE   BAUD RATE                        |
 * ------------------------------------------------
 *   uartns550   9600
 *   uartlite    Configurable only in HW design
 *   ps7_uart    115200 (configured by bootrom/bsp)
 */

#include <stdio.h>
#include "platform.h"
#include "xil_printf.h"
#include "xil_io.h"
#include "xil_types.h"
#include "xstatus.h"
#include "sleep.h"


#define SPI_CTRL_BASE 0x43c00000
#define FPGA_REV_REG 0x00
#define SW_RST_REG 0x04
#define SPI_CTRL_REG 0x08
#define SPI_STATUS_REG 0x0C
#define SPI_TX_REG 0x10
#define SPI_RX_REG 0x14
#define SPI_CLK_DIV_REG 0x18


#define FPGA_REV_EXPECTED 0x5200AAAAU

#define SPI_CTRL_START 0x1U
#define SPI_CTRL_EN 0x2U
#define SPI_STATUS_BUSY 0x1U
#define SPI_STATUS_DONE 0x2U

#define SYS_CLK_HZ 50000000U
#define CLK_DIV_MIN 0x06U
#define CLK_DIV_MAX 0x18U
#define CLK_DIV_DEFAULT 0x18U

#define SPI_TIMEOUT_POLLS 100000U
#define NUM_SAMPLES 16
#define SAMPLE_PERIOD_US 100000U

static inline void Spi_WriteReg(u32 offset, u32 value)
{
    Xil_Out32(SPI_CTRL_BASE + offset, value);
}

static inline u32 Spi_ReadReg(u32 offset)
{
    return Xil_In32(SPI_CTRL_BASE + offset);
}

static u32 Spi_LightLevel(u32 rx_data)
{
    return (rx_data >> 5) & 0xFFU;
}

static u32 Spi_SclkHz(u32 clk_div)
{
    return SYS_CLK_HZ / (2U * (clk_div + 1U));
}

static void PrintMHz(u32 hz)
{
    xil_printf("%d.%03d MHz", hz / 1000000U, (hz % 1000000U) / 1000U);
}

static int Spi_Read(u32 *rx_data)
{
    u32 ctrl;
    u32 status;
    u32 polls = 0;

    (void)Spi_ReadReg(SPI_STATUS_REG);

    Spi_WriteReg(SPI_TX_REG, 0x0000);
    ctrl = Spi_ReadReg(SPI_CTRL_REG) & SPI_CTRL_EN;
    Spi_WriteReg(SPI_CTRL_REG, ctrl | SPI_CTRL_START);

    do {
        status = Spi_ReadReg(SPI_STATUS_REG);
        polls++;
    } while ((status & SPI_STATUS_DONE) == 0U && polls < SPI_TIMEOUT_POLLS);

    if ((status & SPI_STATUS_DONE) == 0U) {
        return XST_FAILURE;
    }

    *rx_data = Spi_ReadReg(SPI_RX_REG);
    return XST_SUCCESS;
}

static void PrintMenu(void)
{
    xil_printf("\r\n========= SPI Controller Menu ==========\r\n");
    xil_printf("Student: Jamal Bhola\n");
    xil_printf("1 - Read from SPI\r\n");
    xil_printf("2 - Enable the SPI controller\r\n");
    xil_printf("3 - Disable the SPI controller\r\n");
    xil_printf("4 - Print all registers and the light level\r\n");
    xil_printf("5 - Set CLK_DIV\r\n");
    xil_printf("6 - Display statistic from last 16\r\n");
    xil_printf("h - Display this menu\r\n");
    xil_printf("r - Software reset\r\n");
    xil_printf("======================================\r\n");
}

static char GetCommand(void)
{
    char c;

    do {
        c = inbyte();
    } while (c == '\r' || c == '\n');
    return c;
}

static int ReadHex(u32 *value)
{
    char c;
    u32 v = 0;
    int digits = 0;

    while (1) {
        c = inbyte();

        if (c == '\r' || c == '\n') {
            if (digits > 0) {
                xil_printf("\r\n");
                *value = v;
                return XST_SUCCESS;
            }
            continue;
        }

        if ((c == '\b' || c == 0x7F) && digits > 0) {
            v >>= 4;
            digits--;
            xil_printf("\b \b");
            continue;
        }

        if ((c == 'x' || c == 'X') && digits == 1 && v == 0U) {
            xil_printf("%c", c);
            digits = 0;
            continue;
        }

        if (c >= '0' && c <= '9') {
            v = (v << 4) | (u32)(c - '0');
        } else if (c >= 'a' && c <= 'f') {
            v = (v << 4) | (u32)(c - 'a' + 10);
        } else if (c >= 'A' && c <= 'F') {
            v = (v << 4) | (u32)(c - 'A' + 10);
        } else {
            xil_printf("%c\r\n", c);
            return XST_FAILURE;
        }

        xil_printf("%c", c);
        digits++;
        if (digits > 8) {
            xil_printf("\r\n");
            return XST_FAILURE;
        }
    }
}

static void Cmd_SingleRead(void)
{
    u32 rx_data;

    if (Spi_Read(&rx_data) != XST_SUCCESS) {
        xil_printf("ERROR: SPI read timed out ");
        xil_printf("Is SPI_EN = 1? Press '2' to enable.\r\n\r\n");
        return;
    }

    xil_printf("[Offset: 0x%02X] SPI_RX_REG = 0x%08X\r\n", SPI_RX_REG, rx_data);
    xil_printf("Light level = %d (0x%02X)\r\n\r\n", Spi_LightLevel(rx_data), Spi_LightLevel(rx_data));
}

static void Cmd_Enable(void)
{
    Spi_WriteReg(SPI_CTRL_REG, SPI_CTRL_EN);
    xil_printf("SPI controller enabled.\r\n");
    xil_printf("[Offset: 0x%02X] SPI_CTRL_REG = 0x%08X\r\n\r\n", SPI_CTRL_REG, Spi_ReadReg(SPI_CTRL_REG));
}

static void Cmd_Disable(void)
{
    Spi_WriteReg(SPI_CTRL_REG, 0x0);
    xil_printf("SPI controller disabled.\r\n");
    xil_printf("[Offset: 0x%02X] SPI_CTRL_REG = 0x%08X\r\n\r\n", SPI_CTRL_REG, Spi_ReadReg(SPI_CTRL_REG));
}

static void Cmd_PrintRegisters(void)
{
    u32 rev = Spi_ReadReg(FPGA_REV_REG);
    u32 sw_rst = Spi_ReadReg(SW_RST_REG);
    u32 ctrl = Spi_ReadReg(SPI_CTRL_REG);
    u32 status = Spi_ReadReg(SPI_STATUS_REG);
    u32 tx = Spi_ReadReg(SPI_TX_REG);
    u32 rx = Spi_ReadReg(SPI_RX_REG);
    u32 clk_div = Spi_ReadReg(SPI_CLK_DIV_REG);

    xil_printf("[Offset: 0x%02X] FPGA_REV_REG = 0x%08X\r\n", FPGA_REV_REG, rev);
    xil_printf("[Offset: 0x%02X] SW_RST_REG = 0x%08X\r\n", SW_RST_REG, sw_rst);
    xil_printf("[Offset: 0x%02X] SPI_CTRL_REG = 0x%08X (SPI_EN = %d)\r\n", SPI_CTRL_REG, ctrl, (ctrl >> 1) & 0x1U);
    xil_printf("[Offset: 0x%02X] SPI_STATUS_REG = 0x%08X (DONE = %d, BUSY = %d)\r\n", SPI_STATUS_REG, status, (status >> 1) & 0x1U, status & 0x1U);
    xil_printf("[Offset: 0x%02X] SPI_TX_REG = 0x%08X\r\n", SPI_TX_REG, tx);
    xil_printf("[Offset: 0x%02X] SPI_RX_REG = 0x%08X\r\n", SPI_RX_REG, rx);
    xil_printf("[Offset: 0x%02X] SPI_CLK_DIV_REG = 0x%08X (SCLK = ", SPI_CLK_DIV_REG, clk_div);
    PrintMHz(Spi_SclkHz(clk_div & 0xFFU));
    xil_printf(")\r\n");
    xil_printf("Light level = %d (0x%02X)\r\n\r\n", Spi_LightLevel(rx), Spi_LightLevel(rx));
}

static void Cmd_SetClkDiv(void)
{
    u32 value;
    u32 readback;

    xil_printf("Enter new CLK_DIV in hex (0x06 to 0x18): ");
    if (ReadHex(&value) != XST_SUCCESS) {
        xil_printf("ERROR: not a valid hexadecimal value.\r\n\r\n");
        return;
    }

    if (value < CLK_DIV_MIN || value > CLK_DIV_MAX) {
        xil_printf("ERROR: 0x%X is out of range. Valid values are 0x%02X to 0x%02X.\r\n\r\n", value, CLK_DIV_MIN, CLK_DIV_MAX);
        return;
    }

    Spi_WriteReg(SPI_CLK_DIV_REG, value);
    readback = Spi_ReadReg(SPI_CLK_DIV_REG);

    if (readback != value) {
        xil_printf("ERROR: wrote 0x%02X but read back 0x%02X.\r\n\r\n", value, readback);
        return;
    }

    xil_printf("[Offset: 0x%02X] SPI_CLK_DIV_REG = 0x%08X\r\n", SPI_CLK_DIV_REG, readback);
    xil_printf("SCLK = ");
    PrintMHz(Spi_SclkHz(readback));
    xil_printf(" (%d Hz)\r\n\r\n", Spi_SclkHz(readback));
}

static void Cmd_MultiSample(void)
{
    u32 rx_data;
    u32 level;
    u32 min = 0xFFU;
    u32 max = 0U;
    u32 sum = 0U;
    u32 avg_x100;
    int i;

    xil_printf("Taking %d samples, %d period\r\n", NUM_SAMPLES, SAMPLE_PERIOD_US / 1000U);

    for (i = 0; i < NUM_SAMPLES; i++) {
        if (Spi_Read(&rx_data) != XST_SUCCESS) {
            xil_printf("ERROR: SPI read %d timed out. Is SPI_EN = 1?\r\n\r\n", i + 1);
            return;
        }

        level = Spi_LightLevel(rx_data);
        xil_printf("Sample %2d: %3d\r\n", i + 1, level);

        if (level < min) {
            min = level;
        }
        if (level > max) {
            max = level;
        }
        sum += level;

        if (i < NUM_SAMPLES - 1) {
            usleep(SAMPLE_PERIOD_US);
        }
    }

    avg_x100 = (sum * 100U) / NUM_SAMPLES;
    xil_printf("Min = %d, Avg = %d.%02d, Max = %d\r\n\r\n", min, avg_x100 / 100U, avg_x100 % 100U, max);
}

static void Cmd_SoftwareReset(void)
{
    Spi_WriteReg(SW_RST_REG, 0x1);
    xil_printf("Software reset issued.\r\n");
    xil_printf("[Offset: 0x%02X] SPI_STATUS_REG = 0x%08X\r\n", SPI_STATUS_REG, Spi_ReadReg(SPI_STATUS_REG));
    xil_printf("[Offset: 0x%02X] SPI_RX_REG = 0x%08X\r\n\r\n", SPI_RX_REG, Spi_ReadReg(SPI_RX_REG));
}

int main(void)
{
    u32 rev;
    char cmd;

    init_platform();

    xil_printf("\r\nSPI Sensor SoC: PMOD ALS on JA\r\n");
    xil_printf("Base Address: 0x%08X\r\n", SPI_CTRL_BASE);

    rev = Spi_ReadReg(FPGA_REV_REG);
    xil_printf("[Offset: 0x%02X] FPGA_REV_REG = 0x%08X", FPGA_REV_REG, rev);
    if (rev != FPGA_REV_EXPECTED) {
        xil_printf(" <-- WARNING: expected 0x%08X\r\n", FPGA_REV_EXPECTED);
    } else {
        xil_printf("\r\n");
    }

    Spi_WriteReg(SPI_CLK_DIV_REG, CLK_DIV_DEFAULT);
    xil_printf("CLK_DIV set to 0x%02X (SCLK = ", CLK_DIV_DEFAULT);
    PrintMHz(Spi_SclkHz(CLK_DIV_DEFAULT));
    xil_printf(")\r\n");

    PrintMenu();

    while (1) {
        xil_printf("Enter command: ");
        cmd = GetCommand();
        xil_printf("%c\r\n", cmd);

        switch (cmd) {
        case '1':
            Cmd_SingleRead();
            break;
        case '2':
            Cmd_Enable();
            break;
        case '3':
            Cmd_Disable();
            break;
        case '4':
            Cmd_PrintRegisters();
            break;
        case '5':
            Cmd_SetClkDiv();
            break;
        case '6':
            Cmd_MultiSample();
            break;
        case 'h':
        case 'H':
            PrintMenu();
            break;
        case 'r':
        case 'R':
            Cmd_SoftwareReset();
            break;
        default:
            xil_printf("Unknown command '%c'. Press 'h' for the menu.\r\n\r\n", cmd);
            break;
        }
    }

    cleanup_platform();
    return 0;
}
