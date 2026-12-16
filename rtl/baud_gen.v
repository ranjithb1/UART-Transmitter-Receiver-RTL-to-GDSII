`timescale 1ns / 1ps
//============================================================================
// Module      : baud_gen
// Description : Parameterized Baud Rate Generator producing 16x oversampling
//               tick (tick_16x) and 1x transmit baud tick (tx_tick) from
//               system clock. Default: 50 MHz clock -> 115,200 bps.
//               Divisor = round(CLK_FREQ / (16 * BAUD_RATE)) = 27
//               Actual Baud = 50,000,000 / (16 * 27) = 115,740.74 bps (+0.47%)
//============================================================================
module baud_gen #(
    parameter integer CLK_FREQ  = 50_000_000,
    parameter integer BAUD_RATE = 115_200
) (
    input  wire clk,
    input  wire rst_n,
    output reg  tick_16x,
    output reg  tx_tick
);
    // Integer divider for 16x oversampling clock enable
    localparam integer DIVISOR = (CLK_FREQ + (8 * BAUD_RATE)) / (16 * BAUD_RATE);
    localparam integer CNT_W   = $clog2(DIVISOR);

    reg [CNT_W-1:0] div_cnt;
    reg [3:0]       os_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div_cnt  <= {CNT_W{1'b0}};
            os_cnt   <= 4'd0;
            tick_16x <= 1'b0;
            tx_tick  <= 1'b0;
        end else begin
            tick_16x <= 1'b0;
            tx_tick  <= 1'b0;
            if (div_cnt == DIVISOR - 1) begin
                div_cnt  <= {CNT_W{1'b0}};
                tick_16x <= 1'b1;
                if (os_cnt == 4'd15) begin
                    os_cnt  <= 4'd0;
                    tx_tick <= 1'b1;
                end else begin
                    os_cnt <= os_cnt + 4'd1;
                end
            end else begin
                div_cnt <= div_cnt + {{(CNT_W-1){1'b0}}, 1'b1};
            end
        end
    end
endmodule
