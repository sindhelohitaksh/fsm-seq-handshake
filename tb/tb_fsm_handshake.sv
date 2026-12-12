`timescale 1ns/1ps

module tb_fsm_handshake;

    // Clock
    logic clk;
    initial clk = 1'b0;
    always #5 clk = ~clk; // 100 MHz (10 ns period)

    // Sequence detector signals
    logic seq_rst_n;
    logic seq_din;
    logic seq_match;

    // Handshake FSM signals (shared stimulus across N=8, N=5, N=2)
    logic hsk_rst_n;
    logic hsk_start;

    logic hsk8_ready, hsk8_busy, hsk8_done;
    logic hsk5_ready, hsk5_busy, hsk5_done;
    logic hsk2_ready, hsk2_busy, hsk2_done;

    // DUT instances
    seq_detect #(
        .PATTERN(4'b1011)
    ) u_seq_detect (
        .clk   (clk),
        .rst_n (seq_rst_n),
        .din   (seq_din),
        .match (seq_match)
    );

    handshake_fsm #(
        .N(8)
    ) u_handshake_n8 (
        .clk   (clk),
        .rst_n (hsk_rst_n),
        .start (hsk_start),
        .ready (hsk8_ready),
        .busy  (hsk8_busy),
        .done  (hsk8_done)
    );

    handshake_fsm #(
        .N(5)
    ) u_handshake_n5 (
        .clk   (clk),
        .rst_n (hsk_rst_n),
        .start (hsk_start),
        .ready (hsk5_ready),
        .busy  (hsk5_busy),
        .done  (hsk5_done)
    );

    handshake_fsm #(
        .N(2)
    ) u_handshake_n2 (
        .clk   (clk),
        .rst_n (hsk_rst_n),
        .start (hsk_start),
        .ready (hsk2_ready),
        .busy  (hsk2_busy),
        .done  (hsk2_done)
    );

    // Golden reference state for seq_detect
    logic [3:0] seq_hist;
    logic [1:0] seq_valid_cnt;
    int         seq_match_count;

    // Golden reference state for handshake_fsm instances
    typedef enum logic [1:0] {
        G_IDLE = 2'd0,
        G_LOAD = 2'd1,
        G_RUN  = 2'd2,
        G_DONE = 2'd3
    } hsk_state_t;

    hsk_state_t g8_state, g5_state, g2_state;
    int         g8_cnt,   g5_cnt,   g2_cnt;

    int err_count;
    int cycle_num;
    int rng_seed;

    // Timeout watchdog
    initial begin
        #100000;
        $display("ERROR: Simulation timeout watchdog expired at time %0t", $time);
        $display("TEST FAILED");
        $finish;
    end

    // VCD dump
    initial begin
        $dumpfile("build/fsm_handshake.vcd");
        $dumpvars(0, tb_fsm_handshake);
    end

    task automatic report_err(input string msg);
        begin
            if (err_count < 20) begin
                $display("FAIL [t=%0t, cycle=%0d]: %s", $time, cycle_num, msg);
            end
            err_count = err_count + 1;
        end
    endtask

    task automatic check_hsk_instance(
        input string      label,
        input hsk_state_t exp_state,
        input logic       got_ready,
        input logic       got_busy,
        input logic       got_done
    );
        logic exp_ready, exp_busy, exp_done;
        begin
            exp_ready = (exp_state == G_IDLE);
            exp_busy  = (exp_state == G_LOAD) || (exp_state == G_RUN);
            exp_done  = (exp_state == G_DONE);

            if ((got_ready !== exp_ready) || (got_busy !== exp_busy) || (got_done !== exp_done)) begin
                report_err($sformatf(
                    "%s mismatch: expected {ready,busy,done}=%b%b%b (state=%0d), got %b%b%b",
                    label, exp_ready, exp_busy, exp_done, exp_state, got_ready, got_busy, got_done
                ));
            end

            if ((got_ready + got_busy + got_done) !== 1) begin
                report_err($sformatf(
                    "%s outputs not one-hot: ready=%b busy=%b done=%b",
                    label, got_ready, got_busy, got_done
                ));
            end
        end
    endtask

    task automatic advance_hsk_golden(
        input  int         param_n,
        inout  hsk_state_t state_v,
        inout  int         cnt_v
    );
        begin
            if (!hsk_rst_n) begin
                state_v = G_IDLE;
                cnt_v   = 0;
            end else begin
                case (state_v)
                    G_IDLE: begin
                        if (hsk_start)
                            state_v = G_LOAD;
                    end
                    G_LOAD: begin
                        state_v = G_RUN;
                        cnt_v   = 0;
                    end
                    G_RUN: begin
                        if (cnt_v == (param_n - 1))
                            state_v = G_DONE;
                        cnt_v = cnt_v + 1;
                    end
                    G_DONE: begin
                        state_v = G_IDLE;
                    end
                    default: begin
                        state_v = G_IDLE;
                    end
                endcase
            end
        end
    endtask

    // Drive one full cycle: check registered outputs at negedge, apply inputs,
    // check Mealy output at negedge+1ns, then advance on posedge.
    task automatic step_cycle(
        input logic next_seq_rst_n,
        input logic next_seq_din,
        input logic next_hsk_rst_n,
        input logic next_hsk_start,
        input logic check_outputs
    );
        logic exp_match;
        begin
            @(negedge clk);
            if (check_outputs) begin
                check_hsk_instance("handshake_fsm(N=8)", g8_state, hsk8_ready, hsk8_busy, hsk8_done);
                check_hsk_instance("handshake_fsm(N=5)", g5_state, hsk5_ready, hsk5_busy, hsk5_done);
                check_hsk_instance("handshake_fsm(N=2)", g2_state, hsk2_ready, hsk2_busy, hsk2_done);
            end

            seq_rst_n = next_seq_rst_n;
            seq_din   = next_seq_din;
            hsk_rst_n = next_hsk_rst_n;
            hsk_start = next_hsk_start;

            #1;
            if (check_outputs) begin
                exp_match = (seq_valid_cnt == 2'd3) && ({seq_hist[2:0], seq_din} == 4'b1011);
                if (seq_match !== exp_match) begin
                    report_err($sformatf(
                        "seq_detect match mismatch: hist=%b din=%b valid_cnt=%0d expected=%b got=%b",
                        seq_hist[2:0], seq_din, seq_valid_cnt, exp_match, seq_match
                    ));
                end
                if (exp_match)
                    seq_match_count = seq_match_count + 1;
            end

            @(posedge clk);
            cycle_num = cycle_num + 1;

            // Update golden seq_detect state
            if (!seq_rst_n) begin
                seq_hist      = 4'b0000;
                seq_valid_cnt = 2'd0;
            end else begin
                seq_hist = {seq_hist[2:0], seq_din};
                if (seq_valid_cnt < 2'd3)
                    seq_valid_cnt = seq_valid_cnt + 2'd1;
            end

            // Update golden handshake_fsm states
            advance_hsk_golden(8, g8_state, g8_cnt);
            advance_hsk_golden(5, g5_state, g5_cnt);
            advance_hsk_golden(2, g2_state, g2_cnt);
        end
    endtask

    task automatic drive_seq_stream(input int len, input logic [31:0] bits_msb_first);
        int i;
        begin
            for (i = len - 1; i >= 0; i = i - 1) begin
                step_cycle(1'b1, bits_msb_first[i], 1'b1, 1'b0, 1'b1);
            end
        end
    endtask

    task automatic run_hsk_transaction(
        input int   total_cycles_to_wait,
        input logic pulse_start_mid_op
    );
        int i;
        begin
            // Pulse start for 1 cycle while in IDLE
            step_cycle(1'b1, 1'b0, 1'b1, 1'b1, 1'b1);
            for (i = 0; i < total_cycles_to_wait; i = i + 1) begin
                // Optionally assert start during LOAD/RUN/DONE to verify non-retriggerability
                step_cycle(1'b1, 1'b0, 1'b1, (pulse_start_mid_op && (i == 0 || i == 3 || i == 8)), 1'b1);
            end
        end
    endtask

    int rand_i;
    int prev_matches;

    initial begin
        err_count       = 0;
        cycle_num       = 0;
        seq_match_count = 0;
        rng_seed        = 32'h2026_1212;

        seq_rst_n     = 1'b0;
        seq_din       = 1'b0;
        hsk_rst_n     = 1'b0;
        hsk_start     = 1'b0;
        seq_hist      = 4'b0000;
        seq_valid_cnt = 2'd0;
        g8_state      = G_IDLE;
        g5_state      = G_IDLE;
        g2_state      = G_IDLE;
        g8_cnt        = 0;
        g5_cnt        = 0;
        g2_cnt        = 0;

        // 1. Initial synchronous reset (3 cycles)
        step_cycle(1'b0, 1'b0, 1'b0, 1'b0, 1'b0);
        step_cycle(1'b0, 1'b1, 1'b0, 1'b1, 1'b0);
        step_cycle(1'b0, 1'b0, 1'b0, 1'b0, 1'b0);

        // Verify idle outputs right after reset release
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1);

        // 2. seq_detect directed tests
        // 2a. Non-match 1010 (verifies match does not fire on din=0 in S101; catches BUG_3)
        prev_matches = seq_match_count;
        drive_seq_stream(4, 4'b1010);
        if (seq_match_count !== prev_matches)
            report_err("seq_detect false match on 4'b1010");

        // Flush with zeros
        drive_seq_stream(3, 3'b000);

        // 2b. Single exact match: 1011
        prev_matches = seq_match_count;
        drive_seq_stream(4, 4'b1011);
        if (seq_match_count !== (prev_matches + 1))
            report_err("seq_detect missed single match on 4'b1011");

        // 2c. Repeated leading 1 before 011: 111011 (catches BUG_2)
        drive_seq_stream(3, 3'b000);
        prev_matches = seq_match_count;
        drive_seq_stream(6, 6'b111011);
        if (seq_match_count !== (prev_matches + 1))
            report_err("seq_detect missed match on repeated-leading-1 stream 6'b111011");

        // 2d. Overlapping matches: 1011011011 -> 3 matches (catches BUG_1)
        drive_seq_stream(3, 3'b000);
        prev_matches = seq_match_count;
        drive_seq_stream(10, 10'b1011011011);
        if (seq_match_count !== (prev_matches + 3))
            report_err($sformatf("seq_detect overlapping count mismatch: expected +3, got +%0d", seq_match_count - prev_matches));

        // 2e. Alternating prefix stream from spec: 10101011 -> 1 match
        drive_seq_stream(3, 3'b000);
        prev_matches = seq_match_count;
        drive_seq_stream(8, 8'b10101011);
        if (seq_match_count !== (prev_matches + 1))
            report_err("seq_detect mismatch on 8'b10101011");

        // 2f. Mid-sequence synchronous reset while in S101 (drive 101, reset, then 1)
        drive_seq_stream(3, 3'b101);
        step_cycle(1'b0, 1'b0, 1'b1, 1'b0, 1'b1); // synchronous reset
        prev_matches = seq_match_count;
        drive_seq_stream(1, 1'b1); // must NOT match because state was reset
        if (seq_match_count !== prev_matches)
            report_err("seq_detect matched after mid-sequence reset");

        // 3. handshake_fsm directed tests
        // 3a. Single transaction with N=8 (1 LOAD + 8 RUN + 1 DONE = 10 cycles to return IDLE),
        //     pulsing start mid-operation to verify non-retriggerability
        run_hsk_transaction(10, 1'b1);

        // 3b. Immediate back-to-back transaction (starts right when ready=1; catches BUG_5)
        run_hsk_transaction(10, 1'b0);

        // 3c. Transaction with 1-cycle idle gap
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1);
        run_hsk_transaction(10, 1'b0);

        // 3d. Mid-operation synchronous reset during RUN (after 4 cycles), then full recovery transaction
        step_cycle(1'b1, 1'b0, 1'b1, 1'b1, 1'b1); // IDLE->LOAD
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1); // LOAD->RUN
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1); // RUN
        step_cycle(1'b1, 1'b0, 1'b0, 1'b0, 1'b1); // assert rst_n=0 mid-RUN
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1); // verify IDLE
        run_hsk_transaction(10, 1'b0);

        // 4. Randomized stress test (fixed seed, 5000 cycles per spec)
        for (rand_i = 0; rand_i < 5000; rand_i = rand_i + 1) begin
            logic r_seq_rst_n;
            logic r_seq_din;
            logic r_hsk_rst_n;
            logic r_hsk_start;
            int   rv;
            rv          = $urandom(rng_seed);
            r_seq_rst_n = ((rv & 32'h1F) != 0); // ~3% reset probability
            r_seq_din   = rv[5];
            r_hsk_rst_n = (((rv >> 6) & 32'h3F) != 0); // ~1.5% reset probability
            r_hsk_start = rv[12];
            step_cycle(r_seq_rst_n, r_seq_din, r_hsk_rst_n, r_hsk_start, 1'b1);
        end

        // Drain final handshake cycle
        step_cycle(1'b1, 1'b0, 1'b1, 1'b0, 1'b1);

        $display("Simulation completed: %0d cycles, %0d seq matches, %0d errors.",
                 cycle_num, seq_match_count, err_count);

        if (err_count == 0) begin
            $display("TEST PASSED");
        end else begin
            $display("TEST FAILED");
        end
        $finish;
    end

endmodule
