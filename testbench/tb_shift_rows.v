`timescale 1ns/1ps

// ============================================================================
// tb_shift_rows.v - unit test for shift_rows.v (spec 7.3, acceptance 12)
// R1 spec example, R2 index pattern, R3 TV1 round 10, R4 uniform bytes,
// R5 200 random vs. a loop-based reference model, R6 inverse round trip.
// Expected values come from docs/03_test_vectors.md or the reference model.
// ============================================================================
module tb_shift_rows;

    reg  [127:0] data_in;
    wire [127:0] data_out;

    integer pass_count;
    integer fail_count;
    integer i;
    integer seed;
    integer rand_fail;
    reg [127:0] rand_in;
    reg [127:0] rand_exp;

    shift_rows DUT (
        .data_in (data_in),
        .data_out(data_out)
    );

    // Reference model written as the textbook formula over the column-major
    // matrix (byte index r + 4c), independent of the RTL's hand wiring.
    function [127:0] ref_shift_rows;
        input [127:0] s;
        integer r, c;
        begin
            ref_shift_rows = 128'd0;
            for (c = 0; c < 4; c = c + 1)
                for (r = 0; r < 4; r = r + 1)
                    ref_shift_rows[127-8*(r+4*c) -: 8] = s[127-8*(r+4*((c+r)%4)) -: 8];
        end
    endfunction

    // Inverse (rotate each row right) used for the round-trip check R6.
    function [127:0] ref_inv_shift_rows;
        input [127:0] s;
        integer r, c;
        begin
            ref_inv_shift_rows = 128'd0;
            for (c = 0; c < 4; c = c + 1)
                for (r = 0; r < 4; r = r + 1)
                    ref_inv_shift_rows[127-8*(r+4*((c+r)%4)) -: 8] = s[127-8*(r+4*c) -: 8];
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
        input [127:0]    exp;
        begin
            data_in = in_value;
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
        #10;

        apply_and_check("R1 spec 7.3 example",
            128'hd42711aee0bf98f1b8b45de51e415230, 128'hd4bf5d30e0b452aeb84111f11e2798e5);
        apply_and_check("R2 index pattern 00..0f",
            128'h000102030405060708090a0b0c0d0e0f, 128'h00050a0f04090e03080d02070c01060b);
        apply_and_check("R3 TV1 round 10",
            128'he9098972cb31075f3d327d94af2e2cb5, 128'he9317db5cb322c723d2e895faf090794);
        apply_and_check("R4 uniform bytes 5a",
            128'h5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a, 128'h5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a);

        // Sanity-check the reference model itself before trusting it.
        check("R5 reference model self-check",
              ref_shift_rows(128'h000102030405060708090a0b0c0d0e0f),
              128'h00050a0f04090e03080d02070c01060b);

        seed = 32'h5A17_0003;
        $display("R5 random seed = %0d", seed);
        rand_fail = 0;
        for (i = 0; i < 200; i = i + 1) begin
            rand_in  = {$random(seed), $random(seed), $random(seed), $random(seed)};
            rand_exp = ref_shift_rows(rand_in);
            data_in  = rand_in;
            #1;
            if (data_out !== rand_exp) begin
                rand_fail = rand_fail + 1;
                $display("[FAIL] R5 random #%0d in=%032h got=%032h expected=%032h",
                         i, rand_in, data_out, rand_exp);
            end
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] R5 200 random vectors match reference model");
        end else
            fail_count = fail_count + 1;

        rand_fail = 0;
        for (i = 0; i < 50; i = i + 1) begin
            rand_in = {$random(seed), $random(seed), $random(seed), $random(seed)};
            data_in = rand_in;
            #1;
            if (ref_inv_shift_rows(data_out) !== rand_in) begin
                rand_fail = rand_fail + 1;
                $display("[FAIL] R6 inverse round trip #%0d in=%032h", i, rand_in);
            end
            #9;
        end
        if (rand_fail == 0) begin
            pass_count = pass_count + 1;
            $display("[PASS] R6 50 random inverse round trips");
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
