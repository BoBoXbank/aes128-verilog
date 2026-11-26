`timescale 1ns/1ps

// ============================================================================
// tb_mix_columns.v - unit test for mix_columns.v (spec 7.4, acceptance 12)
// M1 spec example (+ column 0), M2 bypass, M3/M4 classic column vectors,
// M5 zero, M6 200 random vs. an independent shift-and-add GF(2^8) model,
// M7 random bypass, M8 bypass toggling on the same input.
// ============================================================================
module tb_mix_columns;

    reg  [127:0] data_in;
    reg          bypass;
    wire [127:0] data_out;

    integer pass_count;
    integer fail_count;
    integer i;
    integer seed;
    integer rand_fail;
    reg [127:0] rand_in;
    reg [127:0] rand_exp;

    mix_columns DUT (
        .data_in (data_in),
        .bypass  (bypass),
        .data_out(data_out)
    );

    // Generic GF(2^8) multiply (shift-and-add, reduce by 0x1B). Deliberately
    // a different formulation from the RTL's xtime/mul3 so the check is not
    // just the same code compared with itself.
    function [7:0] gf_mul;
        input [7:0] a;
        input [7:0] b;
        reg [7:0] p;
        reg [7:0] aa;
        reg [7:0] bb;
        integer k;
        begin
            p  = 8'h00;
            aa = a;
            bb = b;
            for (k = 0; k < 8; k = k + 1) begin
                if (bb[0]) p = p ^ aa;
                aa = aa[7] ? ({aa[6:0], 1'b0} ^ 8'h1b) : {aa[6:0], 1'b0};
                bb = bb >> 1;
            end
            gf_mul = p;
        end
    endfunction

    function [127:0] ref_mix_columns;
        input [127:0] s;
        integer c;
        reg [7:0] a0, a1, a2, a3;
        begin
            for (c = 0; c < 4; c = c + 1) begin
                a0 = s[127-32*c -: 8];
                a1 = s[119-32*c -: 8];
                a2 = s[111-32*c -: 8];
                a3 = s[103-32*c -: 8];
                ref_mix_columns[127-32*c -: 8] = gf_mul(8'd2,a0) ^ gf_mul(8'd3,a1) ^ a2 ^ a3;
                ref_mix_columns[119-32*c -: 8] = a0 ^ gf_mul(8'd2,a1) ^ gf_mul(8'd3,a2) ^ a3;
                ref_mix_columns[111-32*c -: 8] = a0 ^ a1 ^ gf_mul(8'd2,a2) ^ gf_mul(8'd3,a3);
                ref_mix_columns[103-32*c -: 8] = gf_mul(8'd3,a0) ^ a1 ^ a2 ^ gf_mul(8'd2,a3);
            end
        end
    endfunction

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
        input [127:0]    in_value;
        input            byp;
        input [127:0]    exp;
        begin
            data_in = in_value;
            bypass  = byp;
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
        bypass     = 1'b0;
        #10;

        apply_and_check("M1 spec 7.4 example (bypass=0)",
            128'hd4bf5d30e0b452aeb84111f11e2798e5, 1'b0, 128'h046681e5e0cb199a48f8d37a2806264c);
        // Spec shows column 0 separately: 04 66 81 e5
        data_in = 128'hd4bf5d30e0b452aeb84111f11e2798e5; bypass = 1'b0; #1;
        check("M1 column 0 = 046681e5", {96'd0, data_out[127:96]}, {96'd0, 32'h046681e5});
        #9;
        apply_and_check("M2 same input bypass=1",
            128'hd4bf5d30e0b452aeb84111f11e2798e5, 1'b1, 128'hd4bf5d30e0b452aeb84111f11e2798e5);
        apply_and_check("M3 classic columns db13../f20a..",
            128'hdb135345f20a225c01010101c6c6c6c6, 1'b0, 128'h8e4da1bc9fdc589d01010101c6c6c6c6);
        apply_and_check("M4 classic columns d4d4../2d26..",
            128'hd4d4d4d52d26314c0000000000000000, 1'b0, 128'hd5d5d7d64d7ebdf80000000000000000);
        apply_and_check("M5 all zero",
            128'h0, 1'b0, 128'h0);

        check("M6 reference model self-check",
              ref_mix_columns(128'hd4bf5d30e0b452aeb84111f11e2798e5),
              128'h046681e5e0cb199a48f8d37a2806264c);

        seed = 32'h5A17_0004;
        $display("M6 random seed = %0d", seed);
        rand_fail = 0;
        for (i = 0; i < 200; i = i + 1) begin
            rand_in  = {$random(seed), $random(seed), $random(seed), $random(seed)};
            rand_exp = ref_mix_columns(rand_in);
            data_in  = rand_in;
            bypass   = 1'b0;
            #1;
            if (data_out !== rand_exp) begin
                rand_fail = rand_fail + 1;
                $display("[FAIL] M6 random #%0d in=%032h got=%032h expected=%032h",
                         i, rand_in, data_out, rand_exp);
            end
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] M6 200 random vectors match reference model");
        end else
            fail_count = fail_count + 1;

        rand_fail = 0;
        for (i = 0; i < 50; i = i + 1) begin
            rand_in = {$random(seed), $random(seed), $random(seed), $random(seed)};
            data_in = rand_in;
            bypass  = 1'b1;
            #1;
            if (data_out !== rand_in) begin
                rand_fail = rand_fail + 1;
                $display("[FAIL] M7 bypass #%0d in=%032h got=%032h", i, rand_in, data_out);
            end
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] M7 50 random vectors pass through with bypass=1");
        end else
            fail_count = fail_count + 1;

        // M8: combinational module must not remember anything between toggles.
        rand_fail = 0;
        for (i = 0; i < 6; i = i + 1) begin
            data_in = 128'hdb135345f20a225c01010101c6c6c6c6;
            bypass  = i[0];
            #1;
            if (data_out !== (i[0] ? 128'hdb135345f20a225c01010101c6c6c6c6
                                   : 128'h8e4da1bc9fdc589d01010101c6c6c6c6))
                rand_fail = rand_fail + 1;
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] M8 bypass toggled 0/1 six times on same input");
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] M8 bypass toggling produced %0d wrong outputs", rand_fail);
        end

        summary_and_finish;
    end

    initial begin
        #100000;
        $display("[TIMEOUT]");
        fail_count = fail_count + 1;
        summary_and_finish;
    end

endmodule
