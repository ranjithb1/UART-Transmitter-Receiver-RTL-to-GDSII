`timescale 1ns / 1ps
//============================================================================
// Module      : uart_tx
// Description : FSM-based UART Transmitter (8N1 default, optional parity).
//               States: IDLE -> START -> DATA -> [PARITY] -> STOP -> IDLE
//               Uses 16x oversampling tick for precise bit-period alignment.
//============================================================================
module uart_tx #(
    parameter integer DATA_BITS  = 8,
    parameter integer PARITY_EN  = 0,  // 0: None, 1: Enabled
    parameter integer PARITY_ODD = 0,  // 0: Even, 1: Odd
    parameter integer STOP_BITS  = 1   // 1 or 2 stop bits
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 tick_16x,
    input  wire                 tx_start,
    input  wire [DATA_BITS-1:0] tx_data,
    output reg                  tx,
    output reg                  tx_busy,
    output reg                  tx_done
);
    // One-hot or binary FSM state encoding (binary 3-bit for compact area)
    localparam [2:0] ST_IDLE   = 3'd0;
    localparam [2:0] ST_START  = 3'd1;
    localparam [2:0] ST_DATA   = 3'd2;
    localparam [2:0] ST_PARITY = 3'd3;
    localparam [2:0] ST_STOP   = 3'd4;

    localparam integer STOP_TICKS = (STOP_BITS == 2) ? 31 : 15;

    reg [2:0]           state;
    reg [3:0]           tick_cnt;
    reg [4:0]           stop_cnt;
    reg [2:0]           bit_idx;
    reg [DATA_BITS-1:0] shift_reg;
    reg                 parity_bit;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= ST_IDLE;
            tick_cnt   <= 4'd0;
            stop_cnt   <= 5'd0;
            bit_idx    <= 3'd0;
            shift_reg  <= {DATA_BITS{1'b0}};
            parity_bit <= 1'b0;
            tx         <= 1'b1; // Idle line is logic HIGH
            tx_busy    <= 1'b0;
            tx_done    <= 1'b0;
        end else begin
            tx_done <= 1'b0; // Single-cycle completion pulse

            case (state)
                ST_IDLE: begin
                    tx       <= 1'b1;
                    tx_busy  <= 1'b0;
                    tick_cnt <= 4'd0;
                    stop_cnt <= 5'd0;
                    bit_idx  <= 3'd0;
                    if (tx_start) begin
                        shift_reg  <= tx_data;
                        parity_bit <= PARITY_ODD ? ~(^tx_data) : (^tx_data);
                        tx_busy    <= 1'b1;
                        tx         <= 1'b0; // Drive start bit immediately
                        state      <= ST_START;
                    end
                end

                ST_START: begin
                    tx <= 1'b0;
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            bit_idx  <= 3'd0;
                            tx       <= shift_reg[0];
                            state    <= ST_DATA;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_DATA: begin
                    tx <= shift_reg[0];
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt  <= 4'd0;
                            shift_reg <= {1'b0, shift_reg[DATA_BITS-1:1]};
                            if (bit_idx == DATA_BITS - 1) begin
                                if (PARITY_EN != 0) begin
                                    tx    <= parity_bit;
                                    state <= ST_PARITY;
                                end else begin
                                    tx       <= 1'b1;
                                    stop_cnt <= 5'd0;
                                    state    <= ST_STOP;
                                end
                            end else begin
                                bit_idx <= bit_idx + 3'd1;
                                tx      <= shift_reg[1];
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_PARITY: begin
                    tx <= parity_bit;
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            stop_cnt <= 5'd0;
                            tx       <= 1'b1;
                            state    <= ST_STOP;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                ST_STOP: begin
                    tx <= 1'b1;
                    if (tick_16x) begin
                        if (stop_cnt == STOP_TICKS[4:0]) begin
                            stop_cnt <= 5'd0;
                            tx_busy  <= 1'b0;
                            tx_done  <= 1'b1;
                            state    <= ST_IDLE;
                        end else begin
                            stop_cnt <= stop_cnt + 5'd1;
                        end
                    end
                end

                default: begin
                    state   <= ST_IDLE;
                    tx      <= 1'b1;
                    tx_busy <= 1'b0;
                end
            endcase
        end
    end
endmodule
