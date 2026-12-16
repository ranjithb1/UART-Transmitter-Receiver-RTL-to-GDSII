`timescale 1ns / 1ps
//============================================================================
// Module      : uart_top
// Description : Top-level Full-Duplex UART Transceiver for RTL-to-GDSII Flow.
//               Integrates baud_gen, uart_tx, and uart_rx with optional
//               internal loopback for BIST / bring-up testing.
//============================================================================
module uart_top #(
    parameter integer CLK_FREQ   = 50_000_000,
    parameter integer BAUD_RATE  = 115_200,
    parameter integer DATA_BITS  = 8,
    parameter integer PARITY_EN  = 0,
    parameter integer PARITY_ODD = 0,
    parameter integer STOP_BITS  = 1
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 loopback_en,
    // Transmit interface
    input  wire                 tx_start,
    input  wire [DATA_BITS-1:0] tx_data,
    output wire                 tx,
    output wire                 tx_busy,
    output wire                 tx_done,
    // Receive interface
    input  wire                 rx,
    output wire [DATA_BITS-1:0] rx_data,
    output wire                 rx_valid,
    output wire                 rx_busy,
    output wire                 rx_frame_err,
    output wire                 rx_parity_err
);
    wire tick_16x;
    wire tx_tick_unused;
    wire rx_mux;

    assign rx_mux = loopback_en ? tx : rx;

    baud_gen #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_baud_gen (
        .clk      (clk),
        .rst_n    (rst_n),
        .tick_16x (tick_16x),
        .tx_tick  (tx_tick_unused)
    );

    uart_tx #(
        .DATA_BITS  (DATA_BITS),
        .PARITY_EN  (PARITY_EN),
        .PARITY_ODD (PARITY_ODD),
        .STOP_BITS  (STOP_BITS)
    ) u_uart_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .tick_16x (tick_16x),
        .tx_start (tx_start),
        .tx_data  (tx_data),
        .tx       (tx),
        .tx_busy  (tx_busy),
        .tx_done  (tx_done)
    );

    uart_rx #(
        .DATA_BITS  (DATA_BITS),
        .PARITY_EN  (PARITY_EN),
        .PARITY_ODD (PARITY_ODD),
        .STOP_BITS  (STOP_BITS)
    ) u_uart_rx (
        .clk           (clk),
        .rst_n         (rst_n),
        .tick_16x      (tick_16x),
        .rx            (rx_mux),
        .rx_data       (rx_data),
        .rx_valid      (rx_valid),
        .rx_busy       (rx_busy),
        .rx_frame_err  (rx_frame_err),
        .rx_parity_err (rx_parity_err)
    );
endmodule
