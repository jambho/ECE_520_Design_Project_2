`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/14/2026 04:34:39 PM
// Design Name: 
// Module Name: spi_fsm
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


module spi_fsm(
        input wire sys_clk,
        input wire sys_rst_n,
        input wire spi_en,
        input wire start,
        input wire fall_en,
        input wire rise_en,
        output reg sclk,
        output reg clk_div_en,
        output reg load,
        output reg latch_rx,
        output reg assert_cs,
        output reg deassert_cs,
        output reg busy,
        output reg done
    );

    localparam IDLE = 2'd0;
    localparam TRANSFER = 2'd1;
    localparam DONE = 2'd2;

    reg [1:0] state;
    reg [4:0] bit_cnt;

    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            state <= IDLE;
            bit_cnt <= 5'd0;
            sclk <= 1'b1;
            clk_div_en <= 1'b0;
            load <= 1'b0;
            latch_rx <= 1'b0;
            assert_cs <= 1'b0;
            deassert_cs <= 1'b0;
            busy <= 1'b0;
            done <= 1'b0;
        end else begin
            load <= 1'b0;
            latch_rx <= 1'b0;
            assert_cs <= 1'b0;
            deassert_cs <= 1'b0;
            done <= 1'b0;

            case (state)
                IDLE: begin
                    sclk <= 1'b1;
                    busy <= 1'b0;
                    clk_div_en <= 1'b0;
                    if (start && spi_en) begin
                        state <= TRANSFER;
                        bit_cnt <= 5'd0;
                        load <= 1'b1;
                        assert_cs <= 1'b1;
                        clk_div_en <= 1'b1;
                        busy <= 1'b1;
                    end
                end

                TRANSFER: begin
                    if (bit_cnt == 5'd16) begin
                        state <= DONE;
                        sclk <= 1'b1;
                        clk_div_en <= 1'b0;
                        deassert_cs <= 1'b1;
                        done <= 1'b1;
                    end else if (fall_en) begin
                        sclk <= 1'b0;
                    end else if (rise_en) begin
                        sclk <= 1'b1;
                        bit_cnt <= bit_cnt + 5'd1;
                        if (bit_cnt == 5'd15) begin
                            latch_rx <= 1'b1;
                        end
                    end
                end

                DONE: begin
                    state <= IDLE;
                    sclk <= 1'b1;
                    busy <= 1'b0;
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end            
endmodule
