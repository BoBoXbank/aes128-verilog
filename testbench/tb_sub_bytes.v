`timescale 1ns/1ps

module tb_sub_bytes;

    reg [127:0] data_in;
    wire [127:0] data_out;

    reg [7:0] expected_byte;
    reg [7:0] group_first;
    reg [7:0] first_bad_v;
    reg [7:0] first_bad_got;
    reg [7:0] first_bad_expected;
    integer pass_count;
    integer fail_count;
    integer value_index;
    integer lane_index;
    integer first_bad_lane;
    integer test_finished;
    reg chunk_ok;

    sub_bytes DUT (
        .data_in(data_in),
        .data_out(data_out)
    );

    function [7:0] gf_mul;
        input [7:0] left_value;
        input [7:0] right_value;
        reg [7:0] product;
        reg [7:0] multiplicand;
        reg [7:0] multiplier;
        reg carry;
        integer bit_index;
        begin
            product = 8'h00;
            multiplicand = left_value;
            multiplier = right_value;
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                if (multiplier[0])
                    product = product ^ multiplicand;
                carry = multiplicand[7];
                multiplicand = {multiplicand[6:0], 1'b0};
                if (carry)
                    multiplicand = multiplicand ^ 8'h1b;
                multiplier = multiplier >> 1;
            end
            gf_mul = product;
        end
    endfunction

    function [7:0] ref_sbox;
        input [7:0] value;
        reg [7:0] inverse;
        reg found;
        integer candidate;
        begin
            if (value == 8'h00) begin
                inverse = 8'h00;
            end else begin
                inverse = 8'h00;
                found = 1'b0;
                for (candidate = 1; candidate < 256; candidate = candidate + 1) begin
                    if (!found && (gf_mul(value, candidate[7:0]) == 8'h01)) begin
                        inverse = candidate[7:0];
                        found = 1'b1;
                    end
                end
            end
            ref_sbox = inverse ^ {inverse[6:0], inverse[7]} ^
                       {inverse[5:0], inverse[7:6]} ^
                       {inverse[4:0], inverse[7:5]} ^
                       {inverse[3:0], inverse[7:4]} ^ 8'h63;
        end
    endfunction

    task check;
        input integer case_number;
        input [8*48-1:0] case_name;
        input [127:0] got;
        input [127:0] expected;
        begin
            if (got === expected) begin
                pass_count = pass_count + 1;
                $display("[PASS] S%0d %0s got=%032h", case_number, case_name, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] S%0d %0s got=%032h expected=%032h", case_number, case_name, got, expected);
            end
        end
    endtask

    task check_byte;
        input integer case_number;
        input [8*48-1:0] case_name;
        input [7:0] got;
        input [7:0] expected;
        begin
            if (got === expected) begin
                pass_count = pass_count + 1;
                $display("[PASS] S%0d %0s got=%02h", case_number, case_name, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] S%0d %0s got=%02h expected=%02h", case_number, case_name, got, expected);
            end
        end
    endtask

    task check_condition;
        input integer case_number;
        input [8*48-1:0] case_name;
        input condition;
        begin
            if (condition === 1'b1) begin
                pass_count = pass_count + 1;
                $display("[PASS] S%0d %0s", case_number, case_name);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] S%0d %0s", case_number, case_name);
            end
        end
    endtask

    task print_summary;
        begin
            $display("==================== SUMMARY ====================");
            $display("PASS = %0d, FAIL = %0d", pass_count, fail_count);
            if (fail_count == 0)
                $display("RESULT: ALL TESTS PASSED");
            else
                $display("RESULT: SOME TESTS FAILED");
        end
    endtask

    initial begin
        pass_count = 0;
        fail_count = 0;
        test_finished = 0;
        data_in = 128'd0;

        data_in = 128'h193de3bea0f4e22b9ac68d2ae9f84808;
        #1;
        check(1, "spec vector", data_out,
              128'hd42711aee0bf98f1b8b45de51e415230);
        check_byte(2, "byte 0 S[19]", data_out[127:120], 8'hd4);
        check_byte(2, "byte 1 S[3d]", data_out[119:112], 8'h27);

        check_condition(3, "reference S-box spot checks",
                        (ref_sbox(8'h00) === 8'h63) &&
                        (ref_sbox(8'h19) === 8'hd4) &&
                        (ref_sbox(8'hff) === 8'h16));

        chunk_ok = 1'b1;
        first_bad_lane = -1;
        group_first = 8'h00;
        for (value_index = 0; value_index < 256; value_index = value_index + 1) begin
            if ((value_index % 16) == 0) begin
                group_first = value_index[7:0];
                chunk_ok = 1'b1;
                first_bad_lane = -1;
            end
            for (lane_index = 0; lane_index < 16; lane_index = lane_index + 1)
                data_in[127-8*lane_index -: 8] = (value_index + lane_index) % 256;
            #1;
            for (lane_index = 0; lane_index < 16; lane_index = lane_index + 1) begin
                expected_byte = ref_sbox((value_index + lane_index) % 256);
                if (data_out[127-8*lane_index -: 8] !== expected_byte) begin
                    if (chunk_ok) begin
                        first_bad_v = value_index[7:0];
                        first_bad_lane = lane_index;
                        first_bad_got = data_out[127-8*lane_index -: 8];
                        first_bad_expected = expected_byte;
                    end
                    chunk_ok = 1'b0;
                end
            end
            if ((value_index % 16) == 15) begin
                if (chunk_ok) begin
                    pass_count = pass_count + 1;
                    $display("[PASS] S3 exhaustive values %0d-%0d across all lanes",
                             group_first, value_index);
                end else begin
                    fail_count = fail_count + 1;
                    $display("[FAIL] S3 exhaustive values %0d-%0d first mismatch v=%02h lane=%0d got=%02h expected=%02h",
                             group_first, value_index, first_bad_v, first_bad_lane,
                             first_bad_got, first_bad_expected);
                end
            end
        end

        data_in = 128'h00102030405060708090a0b0c0d0e0f0;
        #1;
        check(4, "TV2 round 1 input",
              data_out, 128'h63cab7040953d051cd60e0e7ba70e18c);

        data_in = 128'heb40f21e592e38848ba113e71bc342d2;
        #1;
        check(5, "TV1 round 10 input",
              data_out, 128'he9098972cb31075f3d327d94af2e2cb5);

        data_in = 128'h00000000000000000000000000000000;
        #1;
        check(6, "all zero bytes", data_out,
              128'h63636363636363636363636363636363);

        data_in = 128'hffffffffffffffffffffffffffffffff;
        #1;
        check(7, "all ff bytes", data_out,
              128'h16161616161616161616161616161616);

        test_finished = 1;
        print_summary;
        if ($test$plusargs("GUI"))
            $stop;
        else
            $finish;
    end

    initial begin
        #100000;
        if (!test_finished) begin
            $display("[TIMEOUT]");
            fail_count = fail_count + 1;
            print_summary;
            $finish;
        end
    end

endmodule