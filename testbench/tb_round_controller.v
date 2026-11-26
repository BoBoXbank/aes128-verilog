`timescale 1ns/1ps

// ============================================================================
// tb_round_controller.v - unit test for round_controller.v (spec 7.6, rules
// 7-11, contract C4). rk_done is produced by a small model that behaves like
// key_expansion.v: cleared on the edge that accepts key_start, set 12 edges
// later (one cycle after key_expansion outputs rk_index 10), then held at 1.
// Inputs are driven at negedge; outputs are checked at the next negedge.
// C0 invariants are checked every cycle by a monitor.
// ============================================================================
module tb_round_controller;

    reg        clk;
    reg        rst_n;
    reg        start;
    reg        key_valid;
    reg        rk_done;
    wire [3:0] round_num;
    wire       mc_bypass;
    wire       state_load;
    wire       busy;
    wire       done;
    wire       key_start;
    wire       pt_capture;
    wire       round_en;

    integer pass_count;
    integer fail_count;
    integer inv_err;
    integer kcnt;
    integer cycles;
    integer done_count;
    integer bypass_count;
    integer latency_first;
    integer key_busy_first;
    integer i;
    reg     prev_done;
    reg     seq_ok;

    round_controller DUT (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),
        .key_valid (key_valid),
        .rk_done   (rk_done),
        .round_num (round_num),
        .mc_bypass (mc_bypass),
        .state_load(state_load),
        .busy      (busy),
        .done      (done),
        .key_start (key_start),
        .pt_capture(pt_capture),
        .round_en  (round_en)
    );

    always #5 clk = ~clk;

    // ---------------- rk_done model (mirrors key_expansion.v timing) --------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rk_done <= 1'b0;
            kcnt    <= 0;
        end else if (key_start) begin
            rk_done <= 1'b0;
            kcnt    <= 12;
        end else if (kcnt != 0) begin
            kcnt <= kcnt - 1;
            if (kcnt == 1) rk_done <= 1'b1;
        end
    end

    // ---------------- C0 invariant monitor ----------------
    always @(negedge clk) begin
        if (rst_n === 1'b1) begin
            if (key_start && busy)  begin inv_err = inv_err + 1; $display("[FAIL] C0 key_start while busy at %0t", $time); end
            if (pt_capture && busy) begin inv_err = inv_err + 1; $display("[FAIL] C0 pt_capture while busy at %0t", $time); end
            if (done && busy)       begin inv_err = inv_err + 1; $display("[FAIL] C0 done while busy at %0t", $time); end
            if (done && prev_done)  begin inv_err = inv_err + 1; $display("[FAIL] C0 done longer than 1 cycle at %0t", $time); end
            if (mc_bypass !== (round_num == 4'd10)) begin inv_err = inv_err + 1; $display("[FAIL] C0 mc_bypass mismatch at %0t", $time); end
            if (state_load && round_en) begin inv_err = inv_err + 1; $display("[FAIL] C0 state_load and round_en together at %0t", $time); end
            if (done) done_count = done_count + 1;
            if (mc_bypass) bypass_count = bypass_count + 1;
        end
        prev_done = done;
    end

    // ---------------- helpers ----------------
    task check;
        input [8*56-1:0] name;
        input            cond;
        begin
            if (cond === 1'b1) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s", name);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s  (busy=%b done=%b round_num=%0d key_start=%b pt_capture=%b state_load=%b round_en=%b mc_bypass=%b rk_done=%b)",
                         name, busy, done, round_num, key_start, pt_capture, state_load, round_en, mc_bypass, rk_done);
            end
        end
    endtask

    // Drive a key_valid pulse at the current negedge, return at the next one.
    task pulse_key;
        begin
            key_valid = 1'b1;
            #1;
            @(negedge clk);
            key_valid = 1'b0;
        end
    endtask

    task pulse_start;
        begin
            start = 1'b1;
            #1;
            @(negedge clk);
            start = 1'b0;
        end
    endtask

    // Wait at negedges until busy = 0; returns number of busy cycles seen.
    task wait_idle;
        output integer n;
        begin
            n = 0;
            while (busy === 1'b1) begin
                @(negedge clk);
                n = n + 1;
            end
        end
    endtask

    // Load a key and wait until it is ready.
    task load_key;
        begin
            pulse_key;
            wait_idle(cycles);
        end
    endtask

    // Full encryption sequence check starting at a negedge while idle and
    // key loaded. Verifies ROUND0, rounds 1..10, done cycle, latency.
    task run_and_check_sequence;
        input [8*40-1:0] name;
        output integer   lat;
        integer r;
        begin
            seq_ok = 1'b1;
            start  = 1'b1;
            #1;
            if (pt_capture !== 1'b1) seq_ok = 1'b0;
            @(negedge clk);
            start = 1'b0;
            lat = 1;
            // ROUND0
            if (!(busy === 1'b1 && state_load === 1'b1 && round_num === 4'd0 && round_en === 1'b0)) seq_ok = 1'b0;
            for (r = 1; r <= 10; r = r + 1) begin
                @(negedge clk);
                lat = lat + 1;
                if (!(busy === 1'b1 && round_en === 1'b1 && state_load === 1'b0 && round_num === r &&
                      mc_bypass === (r == 10) && done === 1'b0)) begin
                    seq_ok = 1'b0;
                    $display("       %0s: bad cycle for round %0d (round_num=%0d round_en=%b mc_bypass=%b)",
                             name, r, round_num, round_en, mc_bypass);
                end
            end
            @(negedge clk);
            // done cycle: busy=0 and FSM already idle
            if (!(done === 1'b1 && busy === 1'b0 && round_num === 4'd0)) seq_ok = 1'b0;
            check(name, seq_ok);
        end
    endtask

    task summary_and_finish;
        begin
            $display("==================== SUMMARY ====================");
            $display("PASS = %0d, FAIL = %0d", pass_count, fail_count);
            if (fail_count == 0) $display("RESULT: ALL TESTS PASSED");
            else                 $display("RESULT: SOME TESTS FAILED");
            if ($test$plusargs("GUI")) $stop;
            else                       $finish;
        end
    endtask

    task do_reset;
        begin
            rst_n = 1'b0;
            repeat (2) @(negedge clk);
            rst_n = 1'b1;
            @(negedge clk);
        end
    endtask

    // ---------------- main ----------------
    initial begin
        clk = 1'b0; rst_n = 1'b0; start = 1'b0; key_valid = 1'b0;
        pass_count = 0; fail_count = 0; inv_err = 0; done_count = 0; bypass_count = 0;
        prev_done = 1'b0;
        do_reset;

        // C1 reset values
        check("C1 after reset: busy=0 done=0 round_num=0 controls=0",
              busy === 1'b0 && done === 1'b0 && round_num === 4'd0 && mc_bypass === 1'b0 &&
              state_load === 1'b0 && round_en === 1'b0);

        // C2 start before any key -> ignored, not queued
        start = 1'b1; #1;
        check("C2 start before key: pt_capture=0", pt_capture === 1'b0);
        @(negedge clk); start = 1'b0;
        done_count = 0;
        seq_ok = 1'b1;
        for (i = 0; i < 20; i = i + 1) begin
            if (busy !== 1'b0) seq_ok = 1'b0;
            @(negedge clk);
        end
        check("C2 start before key: busy stays 0 for 20 cycles", seq_ok);
        check("C2 start before key: done never pulses", done_count == 0);

        // C3 key expansion handshake
        key_valid = 1'b1; #1;
        check("C3 key_valid in idle -> key_start=1", key_start === 1'b1);
        @(negedge clk); key_valid = 1'b0;
        check("C3 busy=1 at the negedge right after key_valid", busy === 1'b1);
        done_count = 0;
        wait_idle(cycles);
        // wait_idle started at the first busy negedge, so cycles = busy cycles
        key_busy_first = cycles;
        $display("       C3 key expansion busy cycles = %0d", key_busy_first);
        check("C3 busy stayed 1 until rk_done then dropped", busy === 1'b0 && rk_done === 1'b1);
        check("C3 done never pulses during key expansion", done_count == 0);

        // C4 full round sequence + latency
        bypass_count = 0;
        run_and_check_sequence("C4 ROUND0, rounds 1..10, done cycle", latency_first);
        $display("       C4 latency: done seen %0d cycles after the start-accepting edge", latency_first);
        check("C4 mc_bypass high for exactly 1 cycle", bypass_count == 1);
        @(negedge clk);
        check("C4 done is a 1-cycle pulse", done === 1'b0);

        // C5 start again while busy (round 3) -> ignored
        done_count = 0;
        pulse_start;                          // accepted
        repeat (3) @(negedge clk);            // now in round 3
        start = 1'b1; #1;
        check("C5 start during busy: pt_capture=0", pt_capture === 1'b0);
        @(negedge clk); start = 1'b0;
        check("C5 round sequence not restarted (round_num=4)", round_num === 4'd4);
        wait_idle(cycles);
        check("C5 done pulses once, on original schedule", done === 1'b1 && done_count == 1 && cycles == 7);
        @(negedge clk);

        // C6 key_valid during encryption and during key expansion -> ignored
        pulse_start;
        repeat (2) @(negedge clk);
        key_valid = 1'b1; #1;
        check("C6 key_valid during encryption: key_start=0", key_start === 1'b0);
        @(negedge clk); key_valid = 1'b0;
        wait_idle(cycles);
        @(negedge clk);
        pulse_key;                            // real key load
        repeat (3) @(negedge clk);
        key_valid = 1'b1; #1;
        check("C6 key_valid during key expansion: key_start=0", key_start === 1'b0);
        @(negedge clk); key_valid = 1'b0;
        wait_idle(cycles);
        @(negedge clk);

        // C7 start / key_valid in the done cycle are accepted immediately
        pulse_start;
        wait_idle(cycles);                    // now in the done cycle
        check("C7 in done cycle: done=1 busy=0", done === 1'b1 && busy === 1'b0);
        start = 1'b1; #1;
        check("C7 start in done cycle accepted (pt_capture=1)", pt_capture === 1'b1);
        @(negedge clk); start = 1'b0;
        check("C7 busy=1 right after start in done cycle", busy === 1'b1 && state_load === 1'b1);
        wait_idle(cycles);                    // done cycle again
        key_valid = 1'b1; #1;
        check("C7 key_valid in done cycle accepted (key_start=1)", key_start === 1'b1);
        @(negedge clk); key_valid = 1'b0;
        check("C7 busy=1 right after key_valid in done cycle", busy === 1'b1);
        wait_idle(cycles);
        @(negedge clk);

        // C8 key_valid and start together in idle -> key wins
        key_valid = 1'b1; start = 1'b1; #1;
        check("C8 key_valid+start: key_start=1, pt_capture=0", key_start === 1'b1 && pt_capture === 1'b0);
        @(negedge clk); key_valid = 1'b0; start = 1'b0;
        done_count = 0;
        wait_idle(cycles);
        repeat (15) @(negedge clk);
        check("C8 no encryption happened (no done)", done_count == 0);

        // C9 rule 8: three encryptions with one key, identical latency
        seq_ok = 1'b1;
        for (i = 0; i < 3; i = i + 1) begin
            run_and_check_sequence("C9 back-to-back start without new key", cycles);
            if (cycles != latency_first) seq_ok = 1'b0;
            @(negedge clk);
        end
        check("C9 latency constant across runs", seq_ok);

        // C10 reset in the middle of a round -> idle, key forgotten
        pulse_start;
        repeat (4) @(negedge clk);
        rst_n = 1'b0; #1;
        check("C10 async reset mid-round: busy=0 done=0 immediately", busy === 1'b0 && done === 1'b0);
        @(negedge clk); rst_n = 1'b1; @(negedge clk);
        start = 1'b1; #1;
        check("C10 after reset start is ignored (key not loaded)", pt_capture === 1'b0);
        @(negedge clk); start = 1'b0;
        check("C10 still idle", busy === 1'b0);

        // C11 reset in the middle of key expansion
        pulse_key;
        repeat (4) @(negedge clk);
        rst_n = 1'b0; #1;
        check("C11 async reset mid key expansion: busy=0", busy === 1'b0);
        @(negedge clk); rst_n = 1'b1; @(negedge clk);
        start = 1'b1; #1;
        check("C11 after reset start is ignored", pt_capture === 1'b0);
        @(negedge clk); start = 1'b0;

        // C12 stale rk_done: rk_done is still 1 from key #1 when key #2 arrives
        load_key;
        check("C12 precondition: rk_done=1 held after first key", rk_done === 1'b1);
        pulse_key;
        check("C12 new key: busy=1 and rk_done cleared", busy === 1'b1 && rk_done === 1'b0);
        @(negedge clk);
        check("C12 did not leave KEY_EXPAND early", busy === 1'b1);
        wait_idle(cycles);
        // +1 for the negedge consumed above before wait_idle started
        $display("       C12 second key expansion busy cycles = %0d", cycles + 1);
        check("C12 second expansion took the same time as the first", cycles + 1 == key_busy_first);

        check("C0 invariants held on every cycle", inv_err == 0);
        summary_and_finish;
    end

    initial begin
        #200000;
        $display("[TIMEOUT]");
        fail_count = fail_count + 1;
        summary_and_finish;
    end

endmodule
