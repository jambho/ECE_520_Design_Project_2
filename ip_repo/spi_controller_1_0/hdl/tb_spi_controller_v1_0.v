`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/14/2026 06:11:04 PM
// Design Name: 
// Module Name: tb_spi_controller_v1_0
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module tb_spi_controller_v1_0(

    );

    localparam AXI_CLK_PERIOD = 20;
    localparam C_S00_AXI_DATA_WIDTH = 32;
    localparam C_S00_AXI_ADDR_WIDTH = 5;

    localparam FPGA_REV_REG = 5'h00;
    localparam SW_RST_REG = 5'h04;
    localparam SPI_CTRL_REG = 5'h08;
    localparam SPI_STATUS_REG = 5'h0C;
    localparam SPI_TX_REG = 5'h10;
    localparam SPI_RX_REG = 5'h14;
    localparam SPI_CLK_DIV_REG = 5'h18;

    localparam [31:0] FPGA_REV_VALUE = 32'h5200_AAAA;

    reg s00_axi_aclk = 1'b0;
    reg s00_axi_aresetn = 1'b0;
    reg [C_S00_AXI_ADDR_WIDTH-1:0] s00_axi_awaddr = 0;
    reg [2:0] s00_axi_awprot = 3'b000;
    reg s00_axi_awvalid = 1'b0;
    wire s00_axi_awready;
    reg [C_S00_AXI_DATA_WIDTH-1:0] s00_axi_wdata = 0;
    reg [(C_S00_AXI_DATA_WIDTH/8)-1:0] s00_axi_wstrb = 4'hF;
    reg s00_axi_wvalid = 1'b0;
    wire s00_axi_wready;
    wire [1:0] s00_axi_bresp;
    wire s00_axi_bvalid;
    reg s00_axi_bready = 1'b1;
    reg [C_S00_AXI_ADDR_WIDTH-1:0] s00_axi_araddr = 0;
    reg [2:0] s00_axi_arprot = 3'b000;
    reg s00_axi_arvalid = 1'b0;
    wire s00_axi_arready;
    wire [C_S00_AXI_DATA_WIDTH-1:0] s00_axi_rdata;
    wire [1:0] s00_axi_rresp;
    wire s00_axi_rvalid;
    reg s00_axi_rready = 1'b1;

    wire sclk;
    wire cs_n;
    wire mosi;
    reg miso = 1'b0;

    reg [15:0] adc_frame = 16'h1940;
    integer adc_bit = 15;
    integer cs_falls = 0;

    reg [31:0] rd_data;
    integer errors = 0;
    integer polls;

    spi_controller_v1_0 #(
        .C_S00_AXI_DATA_WIDTH(C_S00_AXI_DATA_WIDTH),
        .C_S00_AXI_ADDR_WIDTH(C_S00_AXI_ADDR_WIDTH)
    ) DUT (
        .sclk(sclk),
        .cs_n(cs_n),
        .mosi(mosi),
        .miso(miso),
        .s00_axi_aclk(s00_axi_aclk),
        .s00_axi_aresetn(s00_axi_aresetn),
        .s00_axi_awaddr(s00_axi_awaddr),
        .s00_axi_awprot(s00_axi_awprot),
        .s00_axi_awvalid(s00_axi_awvalid),
        .s00_axi_awready(s00_axi_awready),
        .s00_axi_wdata(s00_axi_wdata),
        .s00_axi_wstrb(s00_axi_wstrb),
        .s00_axi_wvalid(s00_axi_wvalid),
        .s00_axi_wready(s00_axi_wready),
        .s00_axi_bresp(s00_axi_bresp),
        .s00_axi_bvalid(s00_axi_bvalid),
        .s00_axi_bready(s00_axi_bready),
        .s00_axi_araddr(s00_axi_araddr),
        .s00_axi_arprot(s00_axi_arprot),
        .s00_axi_arvalid(s00_axi_arvalid),
        .s00_axi_arready(s00_axi_arready),
        .s00_axi_rdata(s00_axi_rdata),
        .s00_axi_rresp(s00_axi_rresp),
        .s00_axi_rvalid(s00_axi_rvalid),
        .s00_axi_rready(s00_axi_rready)
    );

    always #(AXI_CLK_PERIOD / 2) s00_axi_aclk = ~s00_axi_aclk;

    always @(negedge cs_n) begin
        cs_falls = cs_falls + 1;
        adc_bit = 15;
        miso = 1'b0;
    end

    always @(negedge sclk) begin
        if ((cs_n === 1'b0) && (adc_bit >= 0)) begin
            miso = adc_frame[adc_bit];
            adc_bit = adc_bit - 1;
        end
    end

    task axi_write(input [C_S00_AXI_ADDR_WIDTH-1:0] addr, input [31:0] data);
        reg aw_done;
        reg w_done;
        begin
            aw_done = 1'b0;
            w_done = 1'b0;
            @(posedge s00_axi_aclk);
            s00_axi_awaddr <= addr;
            s00_axi_awvalid <= 1'b1;
            s00_axi_wdata <= data;
            s00_axi_wvalid <= 1'b1;
            while (!(aw_done && w_done)) begin
                @(posedge s00_axi_aclk);
                if (s00_axi_awvalid && s00_axi_awready) begin
                    aw_done = 1'b1;
                    s00_axi_awvalid <= 1'b0;
                end
                if (s00_axi_wvalid && s00_axi_wready) begin
                    w_done = 1'b1;
                    s00_axi_wvalid <= 1'b0;
                end
            end
            @(posedge s00_axi_aclk);
            while (!s00_axi_bvalid) @(posedge s00_axi_aclk);
            $display("[%0t] AXI WRITE addr=0x%02h data=0x%08h", $time, addr, data);
        end
    endtask

    task axi_read(input [C_S00_AXI_ADDR_WIDTH-1:0] addr, output [31:0] data);
        begin
            @(posedge s00_axi_aclk);
            s00_axi_araddr <= addr;
            s00_axi_arvalid <= 1'b1;
            @(posedge s00_axi_aclk);
            while (!s00_axi_arready) @(posedge s00_axi_aclk);
            s00_axi_arvalid <= 1'b0;
            @(posedge s00_axi_aclk);
            while (!s00_axi_rvalid) @(posedge s00_axi_aclk);
            data = s00_axi_rdata;
            $display("[%0t] AXI READ addr=0x%02h data=0x%08h", $time, addr, data);
        end
    endtask

    task check_reg(input [C_S00_AXI_ADDR_WIDTH-1:0] addr, input [31:0] expected);
        begin
            axi_read(addr, rd_data);
            if (rd_data !== expected) begin
                $display("    FAIL: expected 0x%08h", expected);
                errors = errors + 1;
            end else begin
                $display("    PASS");
            end
        end
    endtask

    task check(input condition, input [8*64-1:0] msg);
        begin
            if (condition) begin
                $display("[%0t] PASS: %0s", $time, msg);
            end else begin
                $display("[%0t] FAIL: %0s", $time, msg);
                errors = errors + 1;
            end
        end
    endtask

    task wait_cs_release;
        integer timeout;
        begin
            timeout = 0;
            while ((cs_n !== 1'b0) && (timeout < 100)) begin
                @(posedge s00_axi_aclk);
                timeout = timeout + 1;
            end
            timeout = 0;
            while ((cs_n !== 1'b1) && (timeout < 5000)) begin
                @(posedge s00_axi_aclk);
                timeout = timeout + 1;
            end
            repeat (5) @(posedge s00_axi_aclk);
        end
    endtask

    initial begin
        $timeformat(-9, 0, " ns", 8);

        repeat (5) @(posedge s00_axi_aclk);
        s00_axi_aresetn <= 1'b1;
        repeat (2) @(posedge s00_axi_aclk);

        $display("\n--- Reset values and FPGA_REV_REG ---");
        check_reg(FPGA_REV_REG, FPGA_REV_VALUE);
        check_reg(SW_RST_REG, 32'h0000_0000);
        check_reg(SPI_CTRL_REG, 32'h0000_0000);
        check_reg(SPI_STATUS_REG, 32'h0000_0000);
        check_reg(SPI_TX_REG, 32'h0000_0000);
        check_reg(SPI_RX_REG, 32'h0000_0000);
        check_reg(SPI_CLK_DIV_REG, 32'h0000_0000);
        check(cs_n == 1'b1, "cs_n idle high");
        check(sclk == 1'b1, "sclk idle high");

        $display("\n--- CLK_DIV write and read back ---");
        axi_write(SPI_CLK_DIV_REG, 32'h0000_0006);
        check_reg(SPI_CLK_DIV_REG, 32'h0000_0006);

        $display("\n--- Start a transfer, BUSY = 1 ---");
        adc_frame = 16'h1940;
        axi_write(SPI_TX_REG, 32'h0000_0000);
        axi_write(SPI_CTRL_REG, 32'h0000_0003);
        check_reg(SPI_STATUS_REG, 32'h0000_0001);

        $display("\n--- START reads back as 0 ---");
        check_reg(SPI_CTRL_REG, 32'h0000_0002);

        $display("\n--- Poll BUSY, then read RX ---");
        polls = 0;
        rd_data = 32'h0000_0001;
        while ((rd_data[0] == 1'b1) && (polls < 200)) begin
            axi_read(SPI_STATUS_REG, rd_data);
            polls = polls + 1;
        end
        check(rd_data[0] == 1'b0, "BUSY cleared");
        check(rd_data[1] == 1'b1, "DONE set on the read that saw BUSY = 0");
        check_reg(SPI_RX_REG, 32'h0000_1940);
        $display("    ADC result = %0d", (rd_data[15:0] >> 5) & 8'hFF);

        $display("\n--- DONE clears on read ---");
        adc_frame = 16'h0FE0;
        axi_write(SPI_CTRL_REG, 32'h0000_0003);
        wait_cs_release;
        check_reg(SPI_STATUS_REG, 32'h0000_0002);
        check_reg(SPI_STATUS_REG, 32'h0000_0000);
        check_reg(SPI_RX_REG, 32'h0000_0FE0);

        $display("\n--- SPI_EN = 0 blocks START ---");
        cs_falls = 0;
        axi_write(SPI_CTRL_REG, 32'h0000_0001);
        repeat (50) @(posedge s00_axi_aclk);
        check_reg(SPI_STATUS_REG, 32'h0000_0000);
        check(cs_n == 1'b1, "cs_n stayed high");
        check(cs_falls == 0, "no transfer started");
        check_reg(SPI_CTRL_REG, 32'h0000_0000);

        $display("\n--- Software reset ---");
        adc_frame = 16'h1940;
        axi_write(SPI_CTRL_REG, 32'h0000_0003);
        wait_cs_release;
        axi_write(SW_RST_REG, 32'h0000_0001);
        check_reg(SPI_STATUS_REG, 32'h0000_0000);
        check_reg(SPI_RX_REG, 32'h0000_0000);
        check_reg(SPI_CLK_DIV_REG, 32'h0000_0006);
        check_reg(SPI_CTRL_REG, 32'h0000_0002);
        check_reg(SW_RST_REG, 32'h0000_0000);

        $display("\n--- Reserved bits read as 0 ---");
        axi_write(FPGA_REV_REG, 32'hFFFF_FFFF);
        check_reg(FPGA_REV_REG, FPGA_REV_VALUE);
        axi_write(SW_RST_REG, 32'hFFFF_FFFF);
        check_reg(SW_RST_REG, 32'h0000_0000);
        axi_write(SPI_TX_REG, 32'hFFFF_FFFF);
        check_reg(SPI_TX_REG, 32'h0000_FFFF);
        axi_write(SPI_RX_REG, 32'hFFFF_FFFF);
        check_reg(SPI_RX_REG, 32'h0000_0000);
        axi_write(SPI_STATUS_REG, 32'hFFFF_FFFF);
        axi_write(SPI_CTRL_REG, 32'hFFFF_FFFF);
        check_reg(SPI_CTRL_REG, 32'h0000_0002);
        wait_cs_release;
        check_reg(SPI_STATUS_REG, 32'h0000_0002);
        check_reg(SPI_RX_REG, 32'h0000_1940);
        axi_write(SPI_CLK_DIV_REG, 32'hFFFF_FFFF);
        check_reg(SPI_CLK_DIV_REG, 32'h0000_00FF);
        axi_write(SPI_CLK_DIV_REG, 32'h0000_0006);
        check_reg(SPI_CLK_DIV_REG, 32'h0000_0006);

        repeat (10) @(posedge s00_axi_aclk);
        $display("\n==== AXI simulation finished: %0d error(s) ====\n", errors);
        $finish;
    end
endmodule
