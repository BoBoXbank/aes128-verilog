`timescale 1ns/1ps

// ============================================================================
// tb_add_round_key.v - unit test for add_round_key.v (spec 7.5, acceptance 12)
// A1 spec example (+ first byte), A2 TV1 round 0, A3 TV1 round 10,
// A4 zero key identity, A5 x ^ x = 0, A6 200 random vs. TB XOR.
// ============================================================================
module tb_add_round_key;

    reg  [127:0] data_in;
    reg  [127:0] round_key;
    wire [127:0] data_out;

    integer pass_count;
    integer fail_count;
    integer i;
    integer seed;
    integer rand_fail;
    reg [127:0] ra;
    reg [127:0] rb;

    add_round_key DUT (
        .data_in  (data_in),
        .round_key(round_key),
        .data_out (data_out)
    );

    task check;
        input [8*40-1:0] name;
        input [127:0]    got;
        input [127:0]    exp;
        begin
            if (got === exp) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s got=%032h", name, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s got=%032h expected=%032h", name, got, exp);
            end
        end
    endtask

    task apply_and_check;
        input [8*40-1:0] name;
        input [127:0]    a;
        input [127:0]    k;
        input [127:0]    exp;
        begin
            data_in   = a;
            round_key = k;
            #1;
            check(name, data_out, exp);
            #9;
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

    initial begin
        pass_count = 0;
        fail_count = 0;
        data_in    = 128'd0;
        round_key  = 128'd0;
        #10;

        apply_and_check("A1 spec 7.5 example",
            128'h046681e5e0cb199a48f8d37a2806264c, 128'ha0fafe1788542cb123a339392a6c7605,
            128'ha49c7ff2689f352b6b5bea43026a5049);
        data_in   = 128'h046681e5e0cb199a48f8d37a2806264c;
        round_key = 128'ha0fafe1788542cb123a339392a6c7605;
        #1;
        check("A1 first byte 04^a0=a4", {120'd0, data_out[127:120]}, {120'd0, 8'ha4});
        #9;
        apply_and_check("A2 TV1 round 0",
            128'h3243f6a8885a308d313198a2e0370734, 128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h193de3bea0f4e22b9ac68d2ae9f84808);
        apply_and_check("A3 TV1 round 10",
            128'he9317db5cb322c723d2e895faf090794, 128'hd014f9a8c9ee2589e13f0cc8b6630ca6,
            128'h3925841d02dc09fbdc118597196a0b32);
        apply_and_check("A4 zero key keeps state",
            128'h0123456789abcdeffedcba9876543210, 128'h0,
            128'h0123456789abcdeffedcba9876543210);
        apply_and_check("A5 state == key gives zero",
            128'h0123456789abcdeffedcba9876543210, 128'h0123456789abcdeffedcba9876543210,
            128'h0);

        seed = 32'h5A17_0005;
        $display("A6 random seed = %0d", seed);
        rand_fail = 0;
        for (i = 0; i < 200; i = i + 1) begin
            ra = {$random(seed), $random(seed), $random(seed), $random(seed)};
            rb = {$random(seed), $random(seed), $random(seed), $random(seed)};
            data_in   = ra;
            round_key = rb;
            #1;
            if (data_out !== (ra ^ rb)) begin
                rand_fail = rand_fail + 1;
                $display("[FAIL] A6 random #%0d", i);
            end
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] A6 200 random vectors match TB XOR");
        end else
            fail_count = fail_count + 1;

        summary_and_finish;
    end

    initial begin
        #100000;
        $display("[TIMEOUT]");
        fail_count = fail_count + 1;
        summary_and_finish;
    end

endmodule
