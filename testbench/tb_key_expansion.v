`timescale 1ns/1ps

module tb_key_expansion;

    reg clk;
    reg rst_n;
    reg [127:0] key_in;
    reg key_valid;
    wire [3:0] rk_index;
    wire [127:0] rk_data;
    wire rk_valid;
    wire rk_done;

    localparam [127:0] KEY_A = 128'h2b7e151628aed2a6abf7158809cf4f3c;
    localparam [127:0] KEY_B = 128'h000102030405060708090a0b0c0d0e0f;
    localparam [127:0] KEY_Z = 128'h00000000000000000000000000000000;
    localparam [127:0] KEY_F = 128'hffffffffffffffffffffffffffffffff;

    reg [127:0] captured_keys [0:10];
    reg [127:0] expected_keys [0:10];
    reg [1407:0] schedule_result;
    reg [127:0] random_key;
    reg [7:0] reference_byte;
    reg [31:0] random_seed;
    integer pass_count;
    integer fail_count;
    integer captured_count;
    integer latency_cycles;
    integer test_index;
    integer round_index;
    integer random_index;
    reg test_finished;

    key_expansion DUT (
        .clk(clk),
        .rst_n(rst_n),
        .key_in(key_in),
        .key_valid(key_valid),
        .rk_index(rk_index),
        .rk_data(rk_data),
        .rk_valid(rk_valid),
        .rk_done(rk_done)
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

    // Brute-force inversion keeps this oracle independent from the RTL table.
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

    function [7:0] ref_rcon;
        input [3:0] index;
        begin
            case (index)
                4'd1: ref_rcon = 8'h01;
                4'd2: ref_rcon = 8'h02;
                4'd3: ref_rcon = 8'h04;
                4'd4: ref_rcon = 8'h08;
                4'd5: ref_rcon = 8'h10;
                4'd6: ref_rcon = 8'h20;
                4'd7: ref_rcon = 8'h40;
                4'd8: ref_rcon = 8'h80;
                4'd9: ref_rcon = 8'h1b;
                4'd10: ref_rcon = 8'h36;
                default: ref_rcon = 8'h00;
            endcase
        end
    endfunction

    function [1407:0] ref_key_schedule;
        input [127:0] key;
        reg [31:0] words [0:43];
        reg [31:0] rotated;
        reg [31:0] transformed;
        integer word_index;
        integer round_number;
        begin
            words[0] = key[127:96];
            words[1] = key[95:64];
            words[2] = key[63:32];
            words[3] = key[31:0];
            for (word_index = 4; word_index < 44; word_index = word_index + 1) begin
                if ((word_index % 4) == 0) begin
                    rotated = {words[word_index - 1][23:0], words[word_index - 1][31:24]};
                    transformed = {
                        ref_sbox(rotated[31:24]) ^ ref_rcon(word_index / 4),
                        ref_sbox(rotated[23:16]),
                        ref_sbox(rotated[15:8]),
                        ref_sbox(rotated[7:0])
                    };
                end else begin
                    transformed = words[word_index - 1];
                end
                words[word_index] = words[word_index - 4] ^ transformed;
            end
            for (round_number = 0; round_number < 11; round_number = round_number + 1) begin
                ref_key_schedule[(round_number * 128) +: 128] = {
                    words[round_number * 4],
                    words[round_number * 4 + 1],
                    words[round_number * 4 + 2],
                    words[round_number * 4 + 3]
                };
            end
        end
    endfunction

    task check_rk;
        input integer case_number;
        input integer key_number;
        input integer index;
        input [127:0] got;
        input [127:0] expected;
        begin
            if (got === expected) begin
                pass_count = pass_count + 1;
                $display("[PASS] K%0d key=%0d rk%0d got=%032h", case_number, key_number, index, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] K%0d key=%0d rk%0d got=%032h expected=%032h", case_number, key_number, index, got, expected);
            end
        end
    endtask

    task check_word;
        input integer case_number;
        input [8*32-1:0] label_text;
        input [31:0] got;
        input [31:0] expected;
        begin
            if (got === expected) begin
                pass_count = pass_count + 1;
                $display("[PASS] K%0d %0s got=%08h", case_number, label_text, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] K%0d %0s got=%08h expected=%08h", case_number, label_text, got, expected);
            end
        end
    endtask

    task check_condition;
        input integer case_number;
        input [8*48-1:0] label_text;
        input condition;
        begin
            if (condition === 1'b1) begin
                pass_count = pass_count + 1;
                $display("[PASS] K%0d %0s", case_number, label_text);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] K%0d %0s", case_number, label_text);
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

    task collect_keys;
        integer local_index;
        begin
            captured_count = 0;
            while (rk_done !== 1'b1) begin
                @(posedge clk);
                #1;
                if (rk_valid === 1'b1) begin
                    if (rk_index <= 4'd10) begin
                        captured_keys[rk_index] = rk_data;
                        captured_count = captured_count + 1;
                    end
                end
            end
        end
    endtask

    task do_key;
        input [127:0] key;
        begin
            @(negedge clk);
            key_in = key;
            key_valid = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            key_valid = 1'b0;
            collect_keys;
        end
    endtask

    task set_expected_a;
        begin
            expected_keys[0] = 128'h2b7e151628aed2a6abf7158809cf4f3c;
            expected_keys[1] = 128'ha0fafe1788542cb123a339392a6c7605;
            expected_keys[2] = 128'hf2c295f27a96b9435935807a7359f67f;
            expected_keys[3] = 128'h3d80477d4716fe3e1e237e446d7a883b;
            expected_keys[4] = 128'hef44a541a8525b7fb671253bdb0bad00;
            expected_keys[5] = 128'hd4d1c6f87c839d87caf2b8bc11f915bc;
            expected_keys[6] = 128'h6d88a37a110b3efddbf98641ca0093fd;
            expected_keys[7] = 128'h4e54f70e5f5fc9f384a64fb24ea6dc4f;
            expected_keys[8] = 128'head27321b58dbad2312bf5607f8d292f;
            expected_keys[9] = 128'hac7766f319fadc2128d12941575c006e;
            expected_keys[10] = 128'hd014f9a8c9ee2589e13f0cc8b6630ca6;
        end
    endtask

    task set_expected_b;
        begin
            expected_keys[0] = 128'h000102030405060708090a0b0c0d0e0f;
            expected_keys[1] = 128'hd6aa74fdd2af72fadaa678f1d6ab76fe;
            expected_keys[2] = 128'hb692cf0b643dbdf1be9bc5006830b3fe;
            expected_keys[3] = 128'hb6ff744ed2c2c9bf6c590cbf0469bf41;
            expected_keys[4] = 128'h47f7f7bc95353e03f96c32bcfd058dfd;
            expected_keys[5] = 128'h3caaa3e8a99f9deb50f3af57adf622aa;
            expected_keys[6] = 128'h5e390f7df7a69296a7553dc10aa31f6b;
            expected_keys[7] = 128'h14f9701ae35fe28c440adf4d4ea9c026;
            expected_keys[8] = 128'h47438735a41c65b9e016baf4aebf7ad2;
            expected_keys[9] = 128'h549932d1f08557681093ed9cbe2c974e;
            expected_keys[10] = 128'h13111d7fe3944a17f307a78b4d2b30c5;
        end
    endtask

    task set_expected_z;
        begin
            expected_keys[0] = 128'h00000000000000000000000000000000;
            expected_keys[1] = 128'h62636363626363636263636362636363;
            expected_keys[2] = 128'h9b9898c9f9fbfbaa9b9898c9f9fbfbaa;
            expected_keys[3] = 128'h90973450696ccffaf2f457330b0fac99;
            expected_keys[4] = 128'hee06da7b876a1581759e42b27e91ee2b;
            expected_keys[5] = 128'h7f2e2b88f8443e098dda7cbbf34b9290;
            expected_keys[6] = 128'hec614b851425758c99ff09376ab49ba7;
            expected_keys[7] = 128'h217517873550620bacaf6b3cc61bf09b;
            expected_keys[8] = 128'h0ef903333ba9613897060a04511dfa9f;
            expected_keys[9] = 128'hb1d4d8e28a7db9da1d7bb3de4c664941;
            expected_keys[10] = 128'hb4ef5bcb3e92e21123e951cf6f8f188e;
        end
    endtask

    task set_expected_f;
        begin
            expected_keys[0] = 128'hffffffffffffffffffffffffffffffff;
            expected_keys[1] = 128'he8e9e9e917161616e8e9e9e917161616;
            expected_keys[2] = 128'hadaeae19bab8b80f525151e6454747f0;
            expected_keys[3] = 128'h090e2277b3b69a78e1e7cb9ea4a08c6e;
            expected_keys[4] = 128'he16abd3e52dc2746b33becd8179b60b6;
            expected_keys[5] = 128'he5baf3ceb766d488045d385013c658e6;
            expected_keys[6] = 128'h71d07db3c6b6a93bc2eb916bd12dc98d;
            expected_keys[7] = 128'he90d208d2fbb89b6ed5018dd3c7dd150;
            expected_keys[8] = 128'h96337366b988fad054d8e20d68a5335d;
            expected_keys[9] = 128'h8bf03f233278c5f366a027fe0e0514a3;
            expected_keys[10] = 128'hd60a3588e472f07b82d2d7858cd7c326;
        end
    endtask

    task check_vector;
        input integer case_number;
        input integer key_number;
        integer local_index;
        begin
            for (local_index = 0; local_index < 11; local_index = local_index + 1)
                check_rk(case_number, key_number, local_index,
                         captured_keys[local_index], expected_keys[local_index]);
            check_condition(case_number, "captured exactly 11 round keys", captured_count == 11);
        end
    endtask

    always #5 clk = ~clk;

    initial begin
        clk = 1'b0;
        rst_n = 1'b0;
        key_in = 128'd0;
        key_valid = 1'b0;
        pass_count = 0;
        fail_count = 0;
        captured_count = 0;
        test_finished = 1'b0;
        random_seed = 32'h1badf00d;

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        set_expected_a;
        do_key(KEY_A);
        check_vector(1, 0);
        check_word(1, "w4 equals rk1[127:96]", captured_keys[1][127:96], 32'ha0fafe17);

        set_expected_b;
        do_key(KEY_B);
        check_vector(2, 0);

        set_expected_z;
        do_key(KEY_Z);
        check_vector(3, 0);

        set_expected_f;
        do_key(KEY_F);
        check_vector(4, 0);

        @(negedge clk);
        key_in = KEY_A;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        key_valid = 1'b0;
        captured_count = 0;
        latency_cycles = 0;
        test_index = 0;
        round_index = 0;
        begin : protocol_checks
            reg sequence_ok;
            reg timing_ok;
            reg hold_ok;
            reg valid_low_ok;
            reg [3:0] expected_index;
            begin
                sequence_ok = 1'b1;
                timing_ok = 1'b1;
                hold_ok = 1'b1;
                valid_low_ok = 1'b1;
                expected_index = 4'd0;
                while (rk_done !== 1'b1) begin
                    @(posedge clk);
                    #1;
                    latency_cycles = latency_cycles + 1;
                    if (rk_valid === 1'b1) begin
                        if (rk_index !== expected_index)
                            sequence_ok = 1'b0;
                        // rk_done must stay 0 while round keys are still being
                        // presented (including index 10); it rises one cycle later.
                        if (rk_done !== 1'b0)
                            timing_ok = 1'b0;
                        if (rk_index <= 4'd10) begin
                            captured_keys[rk_index] = rk_data;
                            captured_count = captured_count + 1;
                        end
                        expected_index = expected_index + 4'd1;
                    end else if (rk_done !== 1'b1) begin
                        sequence_ok = 1'b0;
                    end
                end
                // rk_done must rise exactly one cycle after index 10
                if (!(rk_done === 1'b1 && rk_valid === 1'b0 && rk_index === 4'd10))
                    timing_ok = 1'b0;
                for (test_index = 0; test_index < 20; test_index = test_index + 1) begin
                    @(posedge clk);
                    #1;
                    if (rk_done !== 1'b1)
                        hold_ok = 1'b0;
                    if (rk_valid !== 1'b0)
                        valid_low_ok = 1'b0;
                end
                check_condition(5, "exactly 11 valid round keys", captured_count == 11);
                check_condition(5, "rk_done latency is 12 cycles", latency_cycles == 12);
                check_condition(5, "indices 0 through 10 consecutive", sequence_ok && expected_index == 11);
                check_condition(5, "rk_done rises one cycle after index 10", timing_ok);
                check_condition(5, "rk_done holds 20 cycles and rk_valid clears", hold_ok && valid_low_ok);
            end
        end

        set_expected_b;
        @(negedge clk);
        key_in = KEY_B;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        check_condition(6, "rk_done clears after accepting replacement key", rk_done === 1'b0);
        key_valid = 1'b0;
        collect_keys;
        check_vector(6, 0);

        set_expected_z;
        @(negedge clk);
        key_in = KEY_A;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        key_valid = 1'b0;
        begin : wait_for_restart_point
            reg found_index_four;
            begin
                found_index_four = 1'b0;
                while (!found_index_four) begin
                    @(posedge clk);
                    #1;
                    if ((rk_valid === 1'b1) && (rk_index == 4'd4))
                        found_index_four = 1'b1;
                end
            end
        end
        @(negedge clk);
        key_in = KEY_Z;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        check_condition(7, "restart clears prior completion", rk_done === 1'b0);
        key_valid = 1'b0;
        collect_keys;
        check_vector(7, 0);

        set_expected_a;
        @(negedge clk);
        key_in = KEY_A;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        key_valid = 1'b0;
        begin : wait_for_reset_point
            reg found_index_four;
            begin
                found_index_four = 1'b0;
                while (!found_index_four) begin
                    @(posedge clk);
                    #1;
                    if ((rk_valid === 1'b1) && (rk_index == 4'd4))
                        found_index_four = 1'b1;
                end
            end
        end
        rst_n = 1'b0;
        #1;
        check_condition(8, "asynchronous reset clears valid and done",
                        (rk_valid === 1'b0) && (rk_done === 1'b0));
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        set_expected_a;
        do_key(KEY_A);
        check_vector(8, 0);

        set_expected_a;
        @(negedge clk);
        key_in = KEY_A;
        key_valid = 1'b1;
        @(posedge clk);
        #1;
        key_in = KEY_F;
        @(negedge clk);
        key_valid = 1'b0;
        collect_keys;
        check_vector(9, 0);

        reference_byte = ref_sbox(8'h19);
        check_word(10, "reference S-box 19 equals d4", {24'd0, reference_byte}, 32'h000000d4);
        schedule_result = ref_key_schedule(KEY_A);
        check_rk(10, 0, 10, schedule_result[1407:1280],
                 128'hd014f9a8c9ee2589e13f0cc8b6630ca6);
        $display("[INFO] K10 random seed=0x%08h", random_seed);
        for (random_index = 0; random_index < 50; random_index = random_index + 1) begin
            random_key = {$random(random_seed), $random(random_seed),
                          $random(random_seed), $random(random_seed)};
            schedule_result = ref_key_schedule(random_key);
            for (round_index = 0; round_index < 11; round_index = round_index + 1)
                expected_keys[round_index] = schedule_result[(round_index * 128) +: 128];
            do_key(random_key);
            check_vector(10, random_index);
        end

        test_finished = 1'b1;
        print_summary;
        if ($test$plusargs("GUI"))
            $stop;
        else
            $finish;
    end

    initial begin
        #5000000;
        if (!test_finished) begin
            $display("[TIMEOUT]");
            fail_count = fail_count + 1;
            print_summary;
            $finish;
        end
    end

endmodule