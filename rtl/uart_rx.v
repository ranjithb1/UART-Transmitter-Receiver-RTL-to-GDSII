`timescale 1ns / 1ps
//============================================================================
// Module      : uart_rx
// Description : FSM-based UART Receiver with 2-FF metastability synchronizer,
//               16x oversampling mid-bit sampling, start-bit glitch rejection,
//               optional parity check, and framing error detection.
//               States: IDLE -> START -> DATA -> [PARITY] -> STOP -> IDLE
//============================================================================
module uart_rx #(
    parameter integer DATA_BITS  = 8,
    parameter integer PARITY_EN  = 0,  // 0: None, 1: Enabled
    parameter integer PARITY_ODD = 0,  // 0: Even, 1: Odd
    parameter integer STOP_BITS  = 1   // 1 or 2 stop bits
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 tick_16x,
    input  wire                 rx,
    output reg  [DATA_BITS-1:0] rx_data,
    output reg                  rx_valid,
    output reg                  rx_busy,
    output reg                  rx_frame_err,
    output reg                  rx_parity_err
);
    localparam [2:0] ST_IDLE   = 3'd0;
    localparam [2:0] ST_START  = 3'd1;
    localparam [2:0] ST_DATA   = 3'd2;
    localparam [2:0] ST_PARITY = 3'd3;
    localparam [2:0] ST_STOP   = 3'd4;

    // 2-stage synchronizer for asynchronous RX pin
    reg rx_sync_0;
    reg rx_sync_1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync_0 <= 1'b1;
            rx_sync_1 <= 1'b1;
        end else begin
            rx_sync_0 <= rx;
            rx_sync_1 <= rx_sync_0;
        end
    end

    reg [2:0]           state;
    reg [3:0]           tick_cnt;
    reg [2:0]           bit_idx;
    reg [DATA_BITS-1:0] shift_reg;
    reg                 parity_err_lat;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_IDLE;
            tick_cnt       <= 4'd0;
            bit_idx        <= 3'd0;
            shift_reg      <= {DATA_BITS{1'b0}};
            rx_data        <= {DATA_BITS{1'b0}};
            rx_valid       <= 1'b0;
            rx_busy        <= 1'b0;
            rx_frame_err   <= 1'b0;
            rx_parity_err  <= 1'b0;
            parity_err_lat <= 1'b0;
        end else begin
            rx_valid <= 1'b0; // Single-cycle strobe

            case (state)
                ST_IDLE: begin
                    rx_busy        <= 1'b0;
                    tick_cnt       <= 4'd0;
                    bit_idx        <= 3'd0;
                    parity_err_lat <= 1'b0;
                    if (!rx_sync_1) begin
                        // Falling edge / low level detected -> verify start bit
                        rx_busy <= 1'b1;
                        state   <= ST_START;
                    end
                end

                ST_START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) begin
                            // Sample at center of start bit
                            if (!rx_sync_1) begin
                                tick_cnt <= 4'd0;
                                bit_idx  <= 3'd0;
                                state    <= ST_DATA;
                            end else begin
                                // False start / glitch rejected
                                rx_busy <= 1'b0;
                                state   <= ST_IDLE;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt  <= 4'd0;
                            shift_reg <= {rx_sync_1, shift_reg[DATA_BITS-1:1]};
                            if (bit_idx == DATA_BITS - 1) begin
                                if (PARITY_EN != 0) begin
                                    state <= ST_PARITY;
                                end else begin
                                    state <= ST_STOP;
                                end
                            end else begin
                                bit_idx <= bit_idx + 3'd1;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_PARITY: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt       <= 4'd0;
                            parity_err_lat <= (rx_sync_1 != (PARITY_ODD ? ~(^shift_reg) : (^shift_reg)));
                            state          <= ST_STOP;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_STOP: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt      <= 4'd0;
                            rx_busy       <= 1'b0;
                            rx_data       <= shift_reg;
                            rx_parity_err <= parity_err_lat;
                            if (rx_sync_1) begin
                                rx_frame_err <= 1'b0;
                                rx_valid     <= 1'b1;
                            end else begin
                                // Stop bit was low -> framing error
                                rx_frame_err <= 1'b1;
                                rx_valid     <= 1'b0;
                            end
                            state <= ST_IDLE;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                default: begin
                    state   <= ST_IDLE;
                    rx_busy <= 1'b0;
                end
            endcase
        end
    end
endmodule
