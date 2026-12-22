
`timescale 1ns / 1ps

module tb_spi_clock_gen;

    parameter DIV_WIDTH = 8;

    reg clk;
    reg rst_n;
    reg enable;

    reg [DIV_WIDTH-1:0] clk_div;

    reg cpol;
    reg cpha;

    wire sclk;
    wire sample_tick;
    wire shift_tick;

    integer errors;
    integer i;

    // DUT instantiation
    spi_clock_gen #(
        .DIV_WIDTH(DIV_WIDTH)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),
        .enable(enable),
        .clk_div(clk_div),
        .cpol(cpol),
        .cpha(cpha),
        .sclk(sclk),
        .sample_tick(sample_tick),
        .shift_tick(shift_tick)
    );

    // 10 ns system clock
    always #5 clk = ~clk;


    // Reset task
    task reset_dut;
        begin
            @(negedge clk);

            rst_n = 0;
            enable = 0;
            clk_div = 2;
            cpol = 0;
            cpha = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);
            rst_n = 1;

            #1;
        end
    endtask


    // Generic SPI mode and divider verification
    task run_mode;

        input integer mode_cpol;
        input integer mode_cpha;
        input integer divider;
        input integer cycles;

        integer toggles;
        integer samples;
        integer shifts;
        integer j;

        reg previous_sclk;
        reg leading_edge;
        reg expected_sample;
        reg expected_shift;

        integer effective_divider;

        begin

            reset_dut();

            @(negedge clk);

            cpol = mode_cpol;
            cpha = mode_cpha;
            clk_div = divider;
            enable = 1;

            toggles = 0;
            samples = 0;
            shifts = 0;

            effective_divider = (divider == 0) ? 1 : divider;

            for (j = 0; j < cycles; j = j + 1) begin

                @(negedge clk);
                previous_sclk = sclk;

                @(posedge clk);
                #1;

                if (sclk != previous_sclk) begin

                    toggles = toggles + 1;

                    // Identify leading or trailing edge
                    leading_edge = (previous_sclk == mode_cpol);

                    if (mode_cpha == 0)
                        expected_sample = leading_edge;
                    else
                        expected_sample = !leading_edge;

                    expected_shift = !expected_sample;

                    if (sample_tick !== expected_sample) begin
                        $display("ERROR: Sample tick mismatch");
                        errors = errors + 1;
                    end

                    if (shift_tick !== expected_shift) begin
                        $display("ERROR: Shift tick mismatch");
                        errors = errors + 1;
                    end

                    if (sample_tick)
                        samples = samples + 1;

                    if (shift_tick)
                        shifts = shifts + 1;

                end

                else begin

                    if (sample_tick !== 0 || shift_tick !== 0) begin
                        $display("ERROR: Unexpected control pulse");
                        errors = errors + 1;
                    end

                end

            end

            if (toggles != (cycles / effective_divider)) begin
                $display("ERROR: Incorrect SCLK toggle count");
                errors = errors + 1;
            end

            if (samples != shifts) begin
                $display("ERROR: Sample and shift pulse counts differ");
                errors = errors + 1;
            end

            if ((samples + shifts) != toggles) begin
                $display("ERROR: Incorrect total control pulse count");
                errors = errors + 1;
            end

        end

    endtask


    initial begin

        clk = 0;
        rst_n = 0;
        enable = 0;
        clk_div = 2;
        cpol = 0;
        cpha = 0;

        errors = 0;

        $display("--------------------------------------");
        $display("     SPI CLOCK GENERATOR VERIFICATION");
        $display("--------------------------------------");


        // TEST 1: Reset
        $display("TEST 1: Reset verification");

        reset_dut();

        if (sclk !== 0 ||
            sample_tick !== 0 ||
            shift_tick !== 0) begin

            $display("TEST 1 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 1 PASSED");


        // TEST 2: CPOL = 0 idle state
        $display("TEST 2: CPOL = 0 idle state");

        @(negedge clk);
        enable = 0;
        cpol = 0;

        @(posedge clk);
        #1;

        if (sclk !== 0) begin
            $display("TEST 2 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 2 PASSED");


        // TEST 3: CPOL = 1 idle state
        $display("TEST 3: CPOL = 1 idle state");

        @(negedge clk);
        cpol = 1;

        @(posedge clk);
        #1;

        if (sclk !== 1) begin
            $display("TEST 3 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 3 PASSED");


        // TEST 4: Clock divider = 4
        $display("TEST 4: Clock divider operation");

        run_mode(0, 0, 4, 24);

        if (errors == 0)
            $display("TEST 4 PASSED");
        else
            $display("TEST 4 CHECK FAILED COUNTERS");


        // TEST 5: Clock divider = 1
        $display("TEST 5: Minimum clock divider");

        run_mode(0, 0, 1, 20);

        if (errors == 0)
            $display("TEST 5 PASSED");
        else
            $display("TEST 5 CHECK FAILED COUNTERS");


        // TEST 6: SPI Mode 0
        $display("TEST 6: SPI Mode 0 (CPOL=0, CPHA=0)");

        run_mode(0, 0, 2, 24);

        if (errors == 0)
            $display("TEST 6 PASSED");
        else
            $display("TEST 6 CHECK FAILED COUNTERS");


        // TEST 7: SPI Mode 1
        $display("TEST 7: SPI Mode 1 (CPOL=0, CPHA=1)");

        run_mode(0, 1, 2, 24);

        if (errors == 0)
            $display("TEST 7 PASSED");
        else
            $display("TEST 7 CHECK FAILED COUNTERS");


        // TEST 8: SPI Mode 2
        $display("TEST 8: SPI Mode 2 (CPOL=1, CPHA=0)");

        run_mode(1, 0, 2, 24);

        if (errors == 0)
            $display("TEST 8 PASSED");
        else
            $display("TEST 8 CHECK FAILED COUNTERS");


        // TEST 9: SPI Mode 3
        $display("TEST 9: SPI Mode 3 (CPOL=1, CPHA=1)");

        run_mode(1, 1, 2, 24);

        if (errors == 0)
            $display("TEST 9 PASSED");
        else
            $display("TEST 9 CHECK FAILED COUNTERS");


        // TEST 10: Divider zero and restart behaviour
        $display("TEST 10: Divider boundary and restart");

        run_mode(0, 0, 0, 10);

        reset_dut();

        @(negedge clk);
        cpol = 1;
        clk_div = 2;
        enable = 1;

        repeat (3) @(posedge clk);

        @(negedge clk);
        enable = 0;

        @(posedge clk);
        #1;

        if (sclk !== 1 ||
            sample_tick !== 0 ||
            shift_tick !== 0) begin

            $display("TEST 10 FAILED: Disable behaviour");
            errors = errors + 1;

        end
        else
            $display("Disable behaviour verified");

        // Restart
        @(negedge clk);
        enable = 1;

        repeat (2) @(posedge clk);
        #1;

        if (sclk !== 0) begin
            $display("TEST 10 FAILED: Restart behaviour");
            errors = errors + 1;
        end
        else
            $display("Restart behaviour verified");


        // Final result
        if (errors == 0) begin

            $display("--------------------------------------");
            $display("ALL 10 SPI CLOCK GENERATOR TESTS PASSED!");
            $display("--------------------------------------");

        end

        else begin

            $display("--------------------------------------");
            $display("SPI CLOCK GENERATOR VERIFICATION FAILED");
            $display("Total errors = %0d", errors);
            $display("--------------------------------------");

        end

        $finish;

    end

endmodule
