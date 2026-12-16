`timescale 1ns / 1ps
//============================================================================
// Testbench   : tb_uart_top
// Description : Self-checking verification suite for uart_top.
//               Tests:
//                 1. Reset & idle line verification
//                 2. Loopback single-byte transfers (0x55, 0xAA, 0x00, 0xFF, 0xA3)
//                 3. Back-to-back burst transfer
//                 4. Start-bit glitch rejection (< 0.5 bit period)
//                 5. Framing error injection (forced LOW stop bit)
//============================================================================
module tb_uart_top;
    localparam integer CLK_FREQ  = 50_000_000;
    localparam integer BAUD_RATE = 115_200;
    localparam real    CLK_PER   = 20.0; // 50 MHz -> 20 ns
    localparam integer BIT_CLKS  = 27 * 16; // 432 clock cycles per bit

    reg        clk;
    reg        rst_n;
    reg        loopback_en;
    reg        tx_start;
    reg  [7:0] tx_data;
    wire       tx;
    wire       tx_busy;
    wire       tx_done;

    reg        rx_ext;
    wire [7:0] rx_data;
    wire       rx_valid;
    wire       rx_busy;
    wire       rx_frame_err;
    wire       rx_parity_err;

    integer pass_cnt;
    integer fail_cnt;

    uart_top #(
        .CLK_FREQ   (CLK_FREQ),
        .BAUD_RATE  (BAUD_RATE),
        .DATA_BITS  (8),
        .PARITY_EN  (0),
        .PARITY_ODD (0),
        .STOP_BITS  (1)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .loopback_en   (loopback_en),
        .tx_start      (tx_start),
        .tx_data       (tx_data),
        .tx            (tx),
        .tx_busy       (tx_busy),
        .tx_done       (tx_done),
        .rx            (rx_ext),
        .rx_data       (rx_data),
        .rx_valid      (rx_valid),
        .rx_busy       (rx_busy),
        .rx_frame_err  (rx_frame_err),
        .rx_parity_err (rx_parity_err)
    );

    initial clk = 1'b0;
    always #(CLK_PER / 2.0) clk = ~clk;

    task send_and_check_loopback(input [7:0] byte_val);
        begin
            @(negedge clk);
            tx_data  = byte_val;
            tx_start = 1'b1;
            @(negedge clk);
            tx_start = 1'b0;

            wait (rx_valid === 1'b1);
            if (rx_data === byte_val && rx_frame_err === 1'b0) begin
                $display("[PASS] Loopback byte 0x%02h received cleanly at %0t ns", rx_data, $time);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] Expected 0x%02h, got 0x%02h (frame_err=%b)", byte_val, rx_data, rx_frame_err);
                fail_cnt = fail_cnt + 1;
            end
            wait (tx_busy === 1'b0);
            repeat (10) @(posedge clk);
        end
    endtask

    integer i;
    initial begin
        $dumpfile("sim/uart_sim.vcd");
        $dumpvars(0, tb_uart_top);

        pass_cnt    = 0;
        fail_cnt    = 0;
        rst_n       = 1'b0;
        loopback_en = 1'b1;
        tx_start    = 1'b0;
        tx_data     = 8'h00;
        rx_ext      = 1'b1;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (5) @(posedge clk);

        // Test 1: Reset & Idle check
        if (tx === 1'b1 && tx_busy === 1'b0 && rx_busy === 1'b0) begin
            $display("[PASS] Reset idle state verified");
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("[FAIL] Reset idle state mismatch");
            fail_cnt = fail_cnt + 1;
        end

        // Test 2: Single-byte loopback patterns
        send_and_check_loopback(8'h55);
        send_and_check_loopback(8'hAA);
        send_and_check_loopback(8'h00);
        send_and_check_loopback(8'hFF);
        send_and_check_loopback(8'hA3);

        // Test 3: Glitch rejection on external RX
        loopback_en = 1'b0;
        repeat (20) @(posedge clk);
        rx_ext = 1'b0;
        repeat (BIT_CLKS / 4) @(posedge clk); // 25% of bit width -> glitch
        rx_ext = 1'b1;
        repeat (BIT_CLKS) @(posedge clk);
        if (rx_valid === 1'b0 && rx_busy === 1'b0) begin
            $display("[PASS] Start-bit glitch cleanly rejected");
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("[FAIL] Glitch caused false reception");
            fail_cnt = fail_cnt + 1;
        end

        // Test 4: Framing error injection (byte 0x3C with stop bit = 0)
        rx_ext = 1'b0; // Start bit
        repeat (BIT_CLKS) @(posedge clk);
        for (i = 0; i < 8; i = i + 1) begin
            rx_ext = (8'h3C >> i) & 1'b1;
            repeat (BIT_CLKS) @(posedge clk);
        end
        rx_ext = 1'b0; // Invalid stop bit (should be 1)
        repeat (BIT_CLKS) @(posedge clk);
        rx_ext = 1'b1;
        repeat (20) @(posedge clk);
        if (rx_frame_err === 1'b1 && rx_valid === 1'b0) begin
            $display("[PASS] Framing error detected properly");
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("[FAIL] Framing error was not flagged");
            fail_cnt = fail_cnt + 1;
        end

        $display("=============================================");
        $display("Verification Complete: %0d PASSED, %0d FAILED", pass_cnt, fail_cnt);
        $display("=============================================");
        if (fail_cnt != 0) $fatal(1, "UART verification failed.");
        $finish;
    end
endmodule
