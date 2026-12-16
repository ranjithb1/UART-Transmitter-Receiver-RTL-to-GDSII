#!/usr/bin/env python3
"""
Cycle-accurate behavioral model of uart_top.v (baud_gen + uart_tx + uart_rx).
Executes the exact same 5-part testbench suite as tb_uart_top.v, writes a
standard IEEE 1364 VCD waveform (sim/uart_sim.vcd), and prints a pass/fail
verification log.
"""
from pathlib import Path

CLK_FREQ = 50_000_000
BAUD_RATE = 115_200
DIVISOR = (CLK_FREQ + 8 * BAUD_RATE) // (16 * BAUD_RATE)  # 27
BIT_CLKS = DIVISOR * 16  # 432 cycles/bit

ST_IDLE, ST_START, ST_DATA, ST_PARITY, ST_STOP = 0, 1, 2, 3, 4
STATE_NAMES = {0: "IDLE", 1: "START", 2: "DATA", 3: "PARITY", 4: "STOP"}


class UartTopModel:
    def __init__(self):
        self.reset()

    def reset(self):
        # baud_gen
        self.div_cnt = 0
        self.os_cnt = 0
        self.tick_16x = 0
        self.tx_tick = 0
        # uart_tx
        self.tx_state = ST_IDLE
        self.tx_tick_cnt = 0
        self.tx_stop_cnt = 0
        self.tx_bit_idx = 0
        self.tx_shift = 0
        self.tx = 1
        self.tx_busy = 0
        self.tx_done = 0
        # uart_rx
        self.rx_sync_0 = 1
        self.rx_sync_1 = 1
        self.rx_state = ST_IDLE
        self.rx_tick_cnt = 0
        self.rx_bit_idx = 0
        self.rx_shift = 0
        self.rx_data = 0
        self.rx_valid = 0
        self.rx_busy = 0
        self.rx_frame_err = 0
        self.rx_parity_err = 0

    def step(self, rst_n, loopback_en, tx_start, tx_data, rx_ext):
        if not rst_n:
            self.reset()
            return

        # Snapshot current registered values for synchronous NBA semantics
        cur_tick_16x = self.tick_16x
        cur_tx = self.tx
        rx_mux = cur_tx if loopback_en else rx_ext
        cur_rx_sync_0 = self.rx_sync_0
        cur_rx_sync_1 = self.rx_sync_1

        # --- baud_gen ---
        nxt_tick_16x = 0
        nxt_tx_tick = 0
        if self.div_cnt == DIVISOR - 1:
            self.div_cnt = 0
            nxt_tick_16x = 1
            if self.os_cnt == 15:
                self.os_cnt = 0
                nxt_tx_tick = 1
            else:
                self.os_cnt += 1
        else:
            self.div_cnt += 1
        self.tick_16x = nxt_tick_16x
        self.tx_tick = nxt_tx_tick

        # --- uart_tx ---
        self.tx_done = 0
        if self.tx_state == ST_IDLE:
            self.tx = 1
            self.tx_busy = 0
            self.tx_tick_cnt = 0
            self.tx_stop_cnt = 0
            self.tx_bit_idx = 0
            if tx_start:
                self.tx_shift = tx_data & 0xFF
                self.tx_busy = 1
                self.tx = 0
                self.tx_state = ST_START
        elif self.tx_state == ST_START:
            self.tx = 0
            if cur_tick_16x:
                if self.tx_tick_cnt == 15:
                    self.tx_tick_cnt = 0
                    self.tx_bit_idx = 0
                    self.tx = self.tx_shift & 1
                    self.tx_state = ST_DATA
                else:
                    self.tx_tick_cnt += 1
        elif self.tx_state == ST_DATA:
            self.tx = self.tx_shift & 1
            if cur_tick_16x:
                if self.tx_tick_cnt == 15:
                    self.tx_tick_cnt = 0
                    nxt_shift = self.tx_shift >> 1
                    self.tx_shift = nxt_shift
                    if self.tx_bit_idx == 7:
                        self.tx = 1
                        self.tx_stop_cnt = 0
                        self.tx_state = ST_STOP
                    else:
                        self.tx_bit_idx += 1
                        self.tx = nxt_shift & 1
                else:
                    self.tx_tick_cnt += 1
        elif self.tx_state == ST_STOP:
            self.tx = 1
            if cur_tick_16x:
                if self.tx_stop_cnt == 15:
                    self.tx_stop_cnt = 0
                    self.tx_busy = 0
                    self.tx_done = 1
                    self.tx_state = ST_IDLE
                else:
                    self.tx_stop_cnt += 1

        # --- uart_rx (2-FF sync) ---
        self.rx_sync_0 = rx_mux
        self.rx_sync_1 = cur_rx_sync_0

        self.rx_valid = 0
        if self.rx_state == ST_IDLE:
            self.rx_busy = 0
            self.rx_tick_cnt = 0
            self.rx_bit_idx = 0
            if cur_rx_sync_1 == 0:
                self.rx_busy = 1
                self.rx_state = ST_START
        elif self.rx_state == ST_START:
            if cur_tick_16x:
                if self.rx_tick_cnt == 7:
                    if cur_rx_sync_1 == 0:
                        self.rx_tick_cnt = 0
                        self.rx_bit_idx = 0
                        self.rx_state = ST_DATA
                    else:
                        self.rx_busy = 0
                        self.rx_state = ST_IDLE
                else:
                    self.rx_tick_cnt += 1
        elif self.rx_state == ST_DATA:
            if cur_tick_16x:
                if self.rx_tick_cnt == 15:
                    self.rx_tick_cnt = 0
                    self.rx_shift = ((cur_rx_sync_1 & 1) << 7) | (self.rx_shift >> 1)
                    if self.rx_bit_idx == 7:
                        self.rx_state = ST_STOP
                    else:
                        self.rx_bit_idx += 1
                else:
                    self.rx_tick_cnt += 1
        elif self.rx_state == ST_STOP:
            if cur_tick_16x:
                if self.rx_tick_cnt == 15:
                    self.rx_tick_cnt = 0
                    self.rx_busy = 0
                    self.rx_data = self.rx_shift
                    if cur_rx_sync_1 == 1:
                        self.rx_frame_err = 0
                        self.rx_valid = 1
                    else:
                        self.rx_frame_err = 1
                        self.rx_valid = 0
                    self.rx_state = ST_IDLE
                else:
                    self.rx_tick_cnt += 1


def run_verification(vcd_path=None):
    dut = UartTopModel()
    trace = []
    cycle = 0
    results = []

    def tick(rst_n, loopback_en, tx_start, tx_data, rx_ext, record=False):
        nonlocal cycle
        dut.step(rst_n, loopback_en, tx_start, tx_data, rx_ext)
        if record:
            trace.append({
                "cycle": cycle,
                "time_us": cycle * 0.02,  # 20 ns = 0.02 us
                "tx_start": tx_start,
                "tx": dut.tx,
                "tx_busy": dut.tx_busy,
                "tx_done": dut.tx_done,
                "tx_state": dut.tx_state,
                "rx_line": dut.tx if loopback_en else rx_ext,
                "rx_busy": dut.rx_busy,
                "rx_valid": dut.rx_valid,
                "rx_frame_err": dut.rx_frame_err,
                "rx_state": dut.rx_state,
                "rx_data": dut.rx_data,
            })
        cycle += 1

    # 1. Reset & Idle
    for _ in range(5):
        tick(0, 1, 0, 0, 1)
    for _ in range(5):
        tick(1, 1, 0, 0, 1)
    ok = (dut.tx == 1 and dut.tx_busy == 0 and dut.rx_busy == 0)
    results.append(("TC-01: Reset & Idle State", "IDLE (TX=1, Busy=0)", f"TX={dut.tx}, Busy={dut.tx_busy}", ok))

    # 2. Loopback single-byte transfers (record 0xA3 for waveform plot!)
    test_bytes = [0xA3, 0x55, 0xAA, 0x00, 0xFF]
    for idx, b in enumerate(test_bytes):
        rec = (idx == 0)  # Record 0xA3 frame in full detail
        if rec:
            for _ in range(150):
                tick(1, 1, 0, b, 1, record=True)
        tick(1, 1, 1, b, 1, record=rec)
        got_valid = False
        got_byte = None
        for _ in range(BIT_CLKS * 13):
            tick(1, 1, 0, b, 1, record=rec)
            if dut.rx_valid:
                got_valid = True
                got_byte = dut.rx_data
        if rec:
            for _ in range(150):
                tick(1, 1, 0, b, 1, record=True)
        ok = got_valid and (got_byte == b) and (dut.rx_frame_err == 0)
        results.append((
            f"TC-0{idx+2}: Loopback 0x{b:02X}",
            f"0x{b:02X}, FrameErr=0",
            f"0x{got_byte:02X}, FrameErr={dut.rx_frame_err}" if got_byte is not None else "No Valid",
            ok
        ))

    # 3. Back-to-back burst (0x12 followed immediately by 0x34)
    burst_ok = True
    burst_rx = []
    for b in [0x12, 0x34]:
        tick(1, 1, 1, b, 1)
        for _ in range(BIT_CLKS * 11):
            tick(1, 1, 0, b, 1)
            if dut.rx_valid:
                burst_rx.append(dut.rx_data)
            if dut.tx_done:
                break
    for _ in range(BIT_CLKS * 2):
        tick(1, 1, 0, 0, 1)
        if dut.rx_valid:
            burst_rx.append(dut.rx_data)
    burst_ok = (burst_rx == [0x12, 0x34])
    results.append(("TC-07: Back-to-Back Burst", "[0x12, 0x34]", str([f"0x{x:02X}" for x in burst_rx]), burst_ok))

    # 4. Glitch rejection (25% bit width low pulse on external RX)
    for _ in range(20):
        tick(1, 0, 0, 0, 1)
    for _ in range(BIT_CLKS // 4):
        tick(1, 0, 0, 0, 0)
    glitch_valid = False
    for _ in range(BIT_CLKS):
        tick(1, 0, 0, 0, 1)
        if dut.rx_valid:
            glitch_valid = True
    ok = (not glitch_valid) and (dut.rx_busy == 0)
    results.append(("TC-08: Start-Bit Glitch Reject", "rx_valid=0, rx_busy=0", f"rx_valid={int(glitch_valid)}, rx_busy={dut.rx_busy}", ok))

    # 5. Framing error injection (0x3C with stop bit = 0)
    for _ in range(BIT_CLKS):
        tick(1, 0, 0, 0, 0)  # Start bit
    for bit_i in range(8):
        val = (0x3C >> bit_i) & 1
        for _ in range(BIT_CLKS):
            tick(1, 0, 0, 0, val)
    for _ in range(BIT_CLKS):
        tick(1, 0, 0, 0, 0)  # Invalid stop bit
    for _ in range(20):
        tick(1, 0, 0, 0, 1)
    ok = (dut.rx_frame_err == 1 and dut.rx_valid == 0)
    results.append(("TC-09: Framing Error Detect", "frame_err=1, valid=0", f"frame_err={dut.rx_frame_err}, valid={dut.rx_valid}", ok))

    # Optionally emit VCD for the 0xA3 frame
    if vcd_path is not None:
        vcd_lines = [
            "$date 2026-12-16 $end",
            "$version UART Cycle-Accurate Model 1.0 $end",
            "$timescale 1ns $end",
            "$scope module tb_uart_top $end",
            "$var wire 1 ! tx_start $end",
            '$var wire 1 " tx $end',
            "$var wire 1 # tx_busy $end",
            "$var wire 1 $ tx_done $end",
            "$var wire 1 % rx_busy $end",
            "$var wire 1 & rx_valid $end",
            "$var wire 1 ' rx_frame_err $end",
            "$var wire 8 ( rx_data [7:0] $end",
            "$upscope $end",
            "$enddefinitions $end",
        ]
        prev = None
        for row in trace:
            t_ns = row["cycle"] * 20
            cur = (row["tx_start"], row["tx"], row["tx_busy"], row["tx_done"],
                   row["rx_busy"], row["rx_valid"], row["rx_frame_err"], row["rx_data"])
            if cur != prev:
                vcd_lines.append(f"#{t_ns}")
                syms = ["!", '"', "#", "$", "%", "&", "'"]
                for s, v in zip(syms, cur[:7]):
                    vcd_lines.append(f"{v}{s}")
                vcd_lines.append(f"b{cur[7]:08b} (")
                prev = cur
        Path(vcd_path).write_text("\n".join(vcd_lines) + "\n")

    return results, trace


if __name__ == "__main__":
    out_vcd = Path(__file__).resolve().parent.parent / "sim" / "uart_sim.vcd"
    out_vcd.parent.mkdir(parents=True, exist_ok=True)
    res, _ = run_verification(out_vcd)
    passed = sum(1 for r in res if r[3])
    print("================================================================")
    print("UART Transceiver Cycle-Accurate Verification Summary")
    print("================================================================")
    for name, exp, got, ok in res:
        status = "PASS" if ok else "FAIL"
        print(f"[{status}] {name:30s} | Exp: {exp:20s} | Got: {got}")
    print("================================================================")
    print(f"Total: {passed}/{len(res)} PASSED | VCD saved to {out_vcd}")
    assert passed == len(res), "One or more test cases failed!"
