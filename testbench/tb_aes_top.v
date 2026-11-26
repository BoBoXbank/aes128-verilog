`timescale 1ns/1ps

// ============================================================================
// tb_aes_top.v - integration test for aes_top.v (spec 5, 7.7, acceptance 13-15)
// ----------------------------------------------------------------------------
// Set 1  I01-I10 : FIPS-197 TV1 + TV2 and 8 more vectors (docs/03_test_vectors.md)
// Set 2  I11-I18 : extra vectors (docs/03_test_vectors.md)
// Edge   E01-E13 : rules 7-11 and timing contract C4 (busy/done/start/key_valid,
//                  back-to-back, done-cycle acceptance, capture, hold, reset)
// Monitor (every cycle): done is a 1-cycle pulse, busy=0 while done=1,
//                  data_out only changes when done=1 (or during reset).
// All expected ciphertexts were verified with Python `cryptography` AES-128
// and an independent from-scratch GF(2^8) AES model.
// Inputs are driven at negedge; the DUT samples them at posedge.
// ============================================================================
module tb_aes_top;

    reg          clk;
    reg          rst_n;
    reg  [127:0] key_in;
    reg          key_valid;
    reg  [127:0] data_in;
    reg          start;
    wire         busy;
    wire [127:0] data_out;
    wire         done;

    aes_top DUT (
        .clk      (clk),
        .rst_n    (rst_n),
        .key_in   (key_in),
        .key_valid(key_valid),
        .data_in  (data_in),
        .start    (start),
        .busy     (busy),
        .data_out (data_out),
        .done     (done)
    );

    always #5 clk = ~clk;

    // ---------------- keys / vectors (docs/03_test_vectors.md) ----------------
    localparam [127:0] KEY_A  = 128'h2b7e151628aed2a6abf7158809cf4f3c;
    localparam [127:0] KEY_B  = 128'h000102030405060708090a0b0c0d0e0f;
    localparam [127:0] KEY_Z  = 128'h00000000000000000000000000000000;
    localparam [127:0] PT_01  = 128'h3243f6a8885a308d313198a2e0370734;
    localparam [127:0] CT_01  = 128'h3925841d02dc09fbdc118597196a0b32;
    localparam [127:0] PT_02  = 128'h00112233445566778899aabbccddeeff;
    localparam [127:0] CT_02  = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;
    localparam [127:0] CT_11  = 128'h8df4e9aac5c7573a27d8d055d6e4d64b;  // KEY_A, PT_02
    localparam [127:0] CT_12  = 128'h7df76b0c1ab899b33e42f047b91b546f;  // KEY_A, all-zero
    localparam [127:0] CT_13  = 128'h8af2860142f786f409307c1a3f7eaaac;  // KEY_A, all-FF

    integer pass_count;
    integer fail_count;
    integer mon_err;
    integer timing_err;
    integer done_count;
    integer lat_start_first;
    integer lat_key_first;
    integer lat_err;
    integer n;
    integer i;
    reg     prev_done;
    reg [127:0] prev_data_out;
    reg [127:0] held_ct;
    reg     ok;

    // ---------------- monitor ----------------
    always @(negedge clk) begin
        if (rst_n === 1'b1) begin
            if (done === 1'b1 && busy !== 1'b0) begin
                mon_err = mon_err + 1;
                $display("[FAIL] MON busy=1 during done cycle at %0t", $time);
            end
            if (done === 1'b1 && prev_done === 1'b1) begin
                mon_err = mon_err + 1;
                $display("[FAIL] MON done longer than 1 cycle at %0t", $time);
            end
            if (done !== 1'b1 && data_out !== prev_data_out) begin
                mon_err = mon_err + 1;
                $display("[FAIL] MON data_out changed without done at %0t (%032h -> %032h)",
                         $time, prev_data_out, data_out);
            end
            if (done === 1'b1) done_count = done_count + 1;
        end
        prev_done     = done;
        prev_data_out = data_out;
    end

    // ---------------- helpers ----------------
    task check;
        input [8*80-1:0] name;
        input            cond;
        begin
            if (cond === 1'b1) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s", name);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s  (busy=%b done=%b data_out=%032h)", name, busy, done, data_out);
            end
        end
    endtask

    // key_valid pulse at the current negedge; waits until busy=0 and returns
    // at the first idle negedge. Checks busy rises immediately (contract T2).
    task load_key;
        input [127:0] key;
        begin
            key_in    = key;
            key_valid = 1'b1;
            @(negedge clk);
            key_valid = 1'b0;
            if (busy !== 1'b1) begin
                timing_err = timing_err + 1;
                $display("[FAIL] T2 busy not 1 right after key_valid at %0t", $time);
            end
            n = 0;
            while (busy === 1'b1 && n < 1000) begin
                @(negedge clk);
                n = n + 1;
            end
            if (lat_key_first < 0) lat_key_first = n;
            else if (n != lat_key_first) lat_err = lat_err + 1;
        end
    endtask

    // start pulse at the current negedge; returns at the negedge INSIDE the
    // done cycle (the same point the teacher's TB reaches with
    // wait(done==1); @(negedge clk)), after checking data_out.
    task encrypt;
        input [8*80-1:0] label;
        input [127:0]    key_used;
        input [127:0]    pt;
        input [127:0]    exp_ct;
        begin
            data_in = pt;
            start   = 1'b1;
            @(negedge clk);
            start = 1'b0;
            if (busy !== 1'b1) begin
                timing_err = timing_err + 1;
                $display("[FAIL] T3 busy not 1 right after start at %0t", $time);
            end
            n = 1;
            while (done !== 1'b1 && n < 1000) begin
                @(negedge clk);
                n = n + 1;
            end
            if (lat_start_first < 0) lat_start_first = n;
            else if (n != lat_start_first) lat_err = lat_err + 1;
            if (data_out === exp_ct) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s", label);
                $display("       key=%032h plaintext=%032h", key_used, pt);
                $display("       ciphertext=%032h (expected=%032h)", data_out, exp_ct);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s", label);
                $display("       key=%032h plaintext=%032h", key_used, pt);
                $display("       got=%032h expected=%032h", data_out, exp_ct);
            end
        end
    endtask

    task run_case;
        input [8*80-1:0] label;
        input [127:0]    key;
        input [127:0]    pt;
        input [127:0]    exp_ct;
        begin
            load_key(key);
            encrypt(label, key, pt, exp_ct);
        end
    endtask

    // Returns ok=1 if done never rises during the next ncyc cycles.
    task expect_no_done;
        input integer ncyc;
        integer k;
        begin
            ok = 1'b1;
            for (k = 0; k < ncyc; k = k + 1) begin
                @(negedge clk);
                if (done === 1'b1) ok = 1'b0;
            end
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

    task summary_and_finish;
        begin
            $display("");
            $display("Measured latency: busy=1 for %0d cycles per key load, %0d cycles per encryption",
                     lat_key_first, lat_start_first - 1);
            $display("                  (done rises on the %0d-th posedge after the edge that accepted start)",
                     lat_start_first - 1);
            $display("==================== SUMMARY ====================");
            $display("PASS = %0d, FAIL = %0d", pass_count, fail_count);
            if (fail_count == 0) $display("RESULT: ALL TESTS PASSED");
            else                 $display("RESULT: SOME TESTS FAILED");
            $display("=================================================");
            if ($test$plusargs("GUI")) $stop;
            else                       $finish;
        end
    endtask

    // ---------------- main ----------------
    initial begin
        clk = 1'b0; rst_n = 1'b0; key_in = 128'd0; key_valid = 1'b0;
        data_in = 128'd0; start = 1'b0;
        pass_count = 0; fail_count = 0; mon_err = 0; timing_err = 0; lat_err = 0;
        done_count = 0; lat_start_first = -1; lat_key_first = -1;
        prev_done = 1'b0; prev_data_out = 128'd0;
        do_reset;

        // ---------- E01: start before any key (rule 7) ----------
        $display("=== E01 start before any key_valid must be ignored ===");
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        check("E01 busy stays 0 after start without key", busy === 1'b0);
        expect_no_done(50);
        check("E01 no done within 50 cycles and data_out still 0", ok === 1'b1 && data_out === 128'd0);

        // ---------- Set 1: I01-I10 ----------
        $display("");
        $display("=== Set 1: I01-I10 (acceptance 13: I01 = TV1, I02 = TV2) ===");
        run_case("I01 TV1 FIPS-197 Appendix B",      KEY_A, PT_01, CT_01);
        run_case("I02 TV2 FIPS-197 Appendix C.1",    KEY_B, PT_02, CT_02);
        run_case("I03 all-zero key + all-zero pt", 128'h0, 128'h0, 128'h66e94bd4ef8a2c3b884cfa59ca342b2e);
        run_case("I04 all-FF key + all-FF pt",
                 128'hffffffffffffffffffffffffffffffff, 128'hffffffffffffffffffffffffffffffff,
                 128'hbcbf217cb280cf30b2517052193ab979);
        run_case("I05 all-zero key + all-FF pt",
                 128'h0, 128'hffffffffffffffffffffffffffffffff, 128'h3f5b8cc9ea855a0afa7347d23e8d664e);
        run_case("I06 incrementing key + all-zero pt", KEY_B, 128'h0, 128'hc6a13b37878f5b826f4f8162a1c8d879);
        run_case("I07 all-zero key + incrementing pt", 128'h0, KEY_B, 128'h7aca0fd9bcd6ec7c9f97466616e6a282);
        run_case("I08 random key/pt #1", 128'he13b032e112a32b579080f08b1f7ed4c,
                 128'h2e5d3a07f97f21ee232d178a209af6b5, 128'he434f495f239d04dab23441aef64dbba);
        run_case("I09 random key/pt #2", 128'h887f66e8092402aa49f2c1551b27fe53,
                 128'h266e490db138489ce814d58d145a8b4f, 128'h23f18ac60d5eac61a95a2667ef0de734);
        run_case("I10 random key/pt #3", 128'h994fed15c5b2fdaeeff317f157e1e097,
                 128'h8c3f5fd5df3d34f8c08262b03750894f, 128'he4a77a5cf65f92fd9c1ca36407d94392);

        // ---------- Set 2: I11-I18 ----------
        $display("");
        $display("=== Set 2: I11-I18 ===");
        run_case("I11 key A + TV2 plaintext", KEY_A, PT_02, CT_11);
        run_case("I12 key A + all-zero pt", KEY_A, 128'h0, CT_12);
        run_case("I13 key A + all-FF pt", KEY_A, 128'hffffffffffffffffffffffffffffffff, CT_13);
        run_case("I14 key B + TV1 plaintext", KEY_B, PT_01, 128'h89ed5e6a05ca76338135085fe21c40bd);
        run_case("I15 key = pt = 0123..3210", 128'h0123456789abcdeffedcba9876543210,
                 128'h0123456789abcdeffedcba9876543210, 128'ha674f5a389253565260d08dcbed5c971);
        run_case("I16 key 8000..00 + zero pt", 128'h80000000000000000000000000000000,
                 128'h0, 128'h0edd33d3c621e546455bd8ba1418bec8);
        run_case("I17 zero key + pt 8000..00", 128'h0,
                 128'h80000000000000000000000000000000, 128'h3ad78e726c1ec02b7ebfe92b23d9ec34);
        run_case("I18 key ..01 + pt ..01", 128'h00000000000000000000000000000001,
                 128'h00000000000000000000000000000001, 128'ha17e9f69e4f25a8b8620b4af78eefd6f);

        $display("");
        $display("=== Edge cases (acceptance 15, rules 7-11, contract C4) ===");

        // ---------- E02: start during key expansion (rule 7) ----------
        @(negedge clk);
        key_in = KEY_A; key_valid = 1'b1;
        @(negedge clk); key_valid = 1'b0;
        repeat (3) @(negedge clk);
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        while (busy === 1'b1) @(negedge clk);
        expect_no_done(30);
        check("E02 start during key expansion ignored and not queued", ok === 1'b1 && busy === 1'b0);
        encrypt("E02 key still loads correctly afterwards", KEY_A, PT_01, CT_01);

        // ---------- E03: start again while busy (rule 9, teacher's edge case) ----------
        @(negedge clk);
        load_key(KEY_A);
        done_count = 0;
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        check("E03 busy=1 right after start", busy === 1'b1);
        start = 1'b1;                          // repeated start while busy
        @(negedge clk); start = 1'b0;
        while (done !== 1'b1) @(negedge clk);
        check("E03 ciphertext correct after repeated start while busy", data_out === CT_01);
        expect_no_done(15);
        check("E03 done pulsed exactly once", ok === 1'b1 && done_count == 1);

        // ---------- E04: key_valid while encrypting (rule 9) ----------
        load_key(KEY_A);
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        repeat (2) @(negedge clk);
        key_in = KEY_B; key_valid = 1'b1;      // must be ignored
        @(negedge clk); key_valid = 1'b0; key_in = KEY_A;
        while (done !== 1'b1) @(negedge clk);
        check("E04 key_valid during encryption: result still uses key A", data_out === CT_01);
        encrypt("E04 next start still uses key A (key not replaced)", KEY_A, PT_02, CT_11);

        // ---------- E05 + E06: back-to-back with one key (rule 8), start in done cycle ----------
        load_key(KEY_A);
        encrypt("E05 back-to-back #1 (key loaded once)", KEY_A, PT_01, CT_01);
        check("E06 now inside done cycle (done=1, busy=0)", done === 1'b1 && busy === 1'b0);
        encrypt("E05/E06 #2 start issued in the done cycle", KEY_A, PT_02, CT_11);
        encrypt("E05/E06 #3 start issued in the done cycle", KEY_A, 128'h0, CT_12);
        encrypt("E05/E06 #4 start issued in the done cycle", KEY_A, 128'hffffffffffffffffffffffffffffffff, CT_13);

        // ---------- E07: key_valid in the done cycle (teacher's load_key pattern) ----------
        check("E07 inside done cycle before key_valid", done === 1'b1);
        key_in = KEY_B; key_valid = 1'b1;
        @(negedge clk); key_valid = 1'b0;
        check("E07 key_valid in done cycle accepted (busy=1 next cycle)", busy === 1'b1);
        while (busy === 1'b1) @(negedge clk);
        encrypt("E07 encryption uses the new key B", KEY_B, PT_02, CT_02);

        // ---------- E08: key_valid and start in the same cycle ----------
        @(negedge clk);
        done_count = 0;
        key_in = KEY_A; key_valid = 1'b1; data_in = PT_01; start = 1'b1;
        @(negedge clk); key_valid = 1'b0; start = 1'b0;
        check("E08 key_valid+start together: key expansion started", busy === 1'b1);
        while (busy === 1'b1) @(negedge clk);
        expect_no_done(20);
        check("E08 start in the same cycle was ignored (no done)", ok === 1'b1 && done_count == 0);
        encrypt("E08 new key A active afterwards", KEY_A, PT_01, CT_01);

        // ---------- E09: data_in changes right after start is accepted ----------
        @(negedge clk);
        data_in = PT_01; start = 1'b1;
        @(posedge clk); #1;
        data_in = ~PT_01;                      // garbage right after capture edge
        @(negedge clk); start = 1'b0;
        while (done !== 1'b1) @(negedge clk);
        check("E09 plaintext captured at start (data_in changed after)", data_out === CT_01);

        // ---------- E10: key_in changes right after key_valid is accepted ----------
        @(negedge clk);
        key_in = KEY_B; key_valid = 1'b1;
        @(posedge clk); #1;
        key_in = KEY_Z;                        // garbage right after capture edge
        @(negedge clk); key_valid = 1'b0;
        while (busy === 1'b1) @(negedge clk);
        encrypt("E10 key captured at key_valid (key_in changed after)", KEY_B, PT_02, CT_02);

        // ---------- E11: data_out holds (rule 11) ----------
        held_ct = data_out;                    // CT_02
        ok = 1'b1;
        for (i = 0; i < 30; i = i + 1) begin
            @(negedge clk);
            if (data_out !== held_ct) ok = 1'b0;
        end
        check("E11 data_out holds for 30 idle cycles", ok);
        key_in = KEY_A; key_valid = 1'b1;
        @(negedge clk); key_valid = 1'b0;
        repeat (4) @(negedge clk);
        check("E11 data_out holds during key expansion", data_out === held_ct);
        while (busy === 1'b1) @(negedge clk);
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        repeat (5) @(negedge clk);
        check("E11 data_out holds during next encryption (no intermediate state)",
              data_out === held_ct && busy === 1'b1);
        while (done !== 1'b1) @(negedge clk);
        check("E11 data_out updates only at done", data_out === CT_01);

        // ---------- E12: reset in the middle of encryption ----------
        @(negedge clk);
        data_in = PT_02; start = 1'b1;
        @(negedge clk); start = 1'b0;
        repeat (5) @(negedge clk);
        rst_n = 1'b0; #1;
        check("E12 reset mid-encryption: busy=0 done=0 immediately", busy === 1'b0 && done === 1'b0);
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        check("E12 after reset start ignored (key must be reloaded)", busy === 1'b0);
        expect_no_done(30);
        check("E12 no done after reset without new key", ok);
        run_case("E12 reload key B after reset -> TV2 correct", KEY_B, PT_02, CT_02);

        // ---------- E13: reset in the middle of key expansion ----------
        @(negedge clk);
        key_in = KEY_A; key_valid = 1'b1;
        @(negedge clk); key_valid = 1'b0;
        repeat (4) @(negedge clk);
        rst_n = 1'b0; #1;
        check("E13 reset mid key expansion: busy=0 immediately", busy === 1'b0);
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        data_in = PT_01; start = 1'b1;
        @(negedge clk); start = 1'b0;
        check("E13 after reset start ignored", busy === 1'b0);
        run_case("E13 reload key A after reset -> TV1 correct", KEY_A, PT_01, CT_01);

        // ---------- global checks ----------
        $display("");
        check("T2/T3 busy rose immediately after every accepted key_valid/start", timing_err == 0);
        check("T12 latency constant for every key load and every encryption", lat_err == 0);
        check("MON done 1-cycle, busy=0 in done cycle, data_out changes only at done", mon_err == 0);

        summary_and_finish;
    end

    initial begin
        #2000000;
        $display("[TIMEOUT]");
        fail_count = fail_count + 1;
        summary_and_finish;
    end

endmodule
