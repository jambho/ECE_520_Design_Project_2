`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/14/2026 04:20:26 PM
// Design Name: 
// Module Name: spi_clk_div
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


module spi_clk_div(
        input wire sys_clk,
        input wire sys_rst_n,
        input wire [7:0] clk_div,
        input wire en,
        output reg fall_en,
        output reg rise_en
    );

    reg[7:0] count;
    reg phase;

    always @(posedge sys_clk) begin
        if(!sys_rst_n) begin
            count <= 8'd0;
            phase <= 1'b0;
            fall_en <= 1'b0;
            rise_en <= 1'b0;
        end else if (!en) begin
            count <= 8'd0;
            phase <= 1'b0;
            fall_en <= 1'b0;
            rise_en <= 1'b0;
        end else if (count >= clk_div) begin
            count <= 8'd0;
            phase <= ~phase;
            fall_en <= ~phase;
            rise_en <= phase;
        end else begin 
            count <= count + 8'd1;
            fall_en <= 1'b0;
            rise_en <= 1'b0;
        end
    end
endmodule

