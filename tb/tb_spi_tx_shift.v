
`timescale 1ns / 1ps

module tb_spi_tx_shift;

    parameter DATA_WIDTH = 8;

    reg clk;
    reg rst_n;

    reg load;
    reg [DATA_WIDTH-1:0] parallel_data;

    reg shift_tick;
    reg cpha;

    wire mosi;
    wire busy;
    wire done;

    integer errors;
    integer i;

    // DUT instantiation
    spi_tx_shift #(
        .DATA_WIDTH(DATA_WIDTH)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),
        .load(load),
        .parallel_data(parallel_data),
        .shift_tick(shift_tick),
        .cpha(cpha),
        .mosi(mosi),
        .busy(busy),
        .done(done)
    );

    // 10 ns system clock
    always #5 clk = ~clk;


    // Reset task
    task reset_dut;
        begin
            @(negedge clk);

            rst_n = 0;
            load = 0;
            shift_tick = 0;
            parallel_data = 0;
            cpha = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);
            rst_n = 1;

            #1;
        end
    endtask


    // Parallel load task
    task load_data;
        input [DATA_WIDTH-1:0] value;

        begin
            @(negedge clk);

            parallel_data = value;
            load = 1;

            @(posedge clk);
            #1;

            load = 0;
        end
    endtask


    // Generate one shift tick
    task apply_shift;
        begin
            @(negedge clk);

            shift_tick = 1;

            @(posedge clk);
            #1;

            shift_tick = 0;
        end
    endtask


    initial begin

        clk = 0;
        rst_n = 0;

        load = 0;
        parallel_data = 0;

        shift_tick = 0;
        cpha = 0;

        errors = 0;

        $display("----------------------------------------");
        $display("    SPI TX SHIFT REGISTER VERIFICATION");
        $display("----------------------------------------");


        // TEST 1: Reset verification
        $display("TEST 1: Reset verification");

        reset_dut();

        if (busy !== 0 || done !== 0 || mosi !== 0) begin
            $display("TEST 1 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 1 PASSED");


        // TEST 2: Shift while idle
        $display("TEST 2: Shift operation while idle");

        apply_shift();

        if (busy !== 0 || done !== 0) begin
            $display("TEST 2 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 2 PASSED");


        // TEST 3: CPHA 0 parallel loading
        $display("TEST 3: CPHA 0 parallel loading");

        cpha = 0;
        load_data(8'hB2);

        if (busy !== 1 || mosi !== 1) begin
            $display("TEST 3 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 3 PASSED");


        // TEST 4: CPHA 0 MSB-first transmission
        $display("TEST 4: CPHA 0 serial transmission");

        // First bit (MSB) was presented during loading.
        // Check the remaining seven bits.
        for (i = DATA_WIDTH-2; i >= 0; i = i - 1) begin

            apply_shift();

            if (mosi !== ((8'hB2 >> i) & 1'b1)) begin
                $display("TEST 4 FAILED at bit %0d", i);
                errors = errors + 1;
            end

        end

        if (busy !== 1) begin
            $display("TEST 4 FAILED: Busy cleared too early");
            errors = errors + 1;
        end

        else
            $display("TEST 4 PASSED");


        // TEST 5: CPHA 0 completion
        $display("TEST 5: CPHA 0 completion");

        apply_shift();

        if (busy !== 0 || done !== 1) begin
            $display("TEST 5 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 5 PASSED");


        // TEST 6: Done pulse duration
        $display("TEST 6: Done pulse duration");

        @(posedge clk);
        #1;

        if (done !== 0) begin
            $display("TEST 6 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 6 PASSED");


        // TEST 7: CPHA 1 loading
        $display("TEST 7: CPHA 1 parallel loading");

        reset_dut();

        cpha = 1;
        load_data(8'hB2);

        if (busy !== 1 || mosi !== 0) begin
            $display("TEST 7 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 7 PASSED");


        // TEST 8: CPHA 1 MSB-first transmission
        $display("TEST 8: CPHA 1 serial transmission");

        for (i = DATA_WIDTH-1; i >= 0; i = i - 1) begin

            apply_shift();

            if (mosi !== ((8'hB2 >> i) & 1'b1)) begin
                $display("TEST 8 FAILED at bit %0d", i);
                errors = errors + 1;
            end

        end

        if (busy !== 0 || done !== 1) begin
            $display("TEST 8 FAILED: Completion error");
            errors = errors + 1;
        end

        else
            $display("TEST 8 PASSED");


        // TEST 9: Load request while busy
        $display("TEST 9: Load request while busy");

        reset_dut();

        cpha = 1;
        load_data(8'hBC);

        // Attempt to load another byte while busy
        @(negedge clk);
        parallel_data = 8'h00;
        load = 1;

        @(posedge clk);
        #1;

        load = 0;

        // Original byte must remain intact.
        apply_shift();

        if (mosi !== 1 || busy !== 1) begin
            $display("TEST 9 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 9 PASSED");


        // TEST 10: Reset during active transmission
        $display("TEST 10: Reset during active transmission");

        reset_dut();

        cpha = 0;
        load_data(8'hA5);

        apply_shift();

        // Reset during an active transfer
        reset_dut();

        if (busy !== 0 || done !== 0 || mosi !== 0) begin
            $display("TEST 10 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 10 PASSED");


        // Final result
        $display("----------------------------------------");

        if (errors == 0) begin

            $display("ALL 10 SPI TX SHIFT REGISTER TESTS PASSED!");

        end

        else begin

            $display("SPI TX SHIFT REGISTER VERIFICATION FAILED");
            $display("Total errors = %0d", errors);

        end

        $display("----------------------------------------");

        $finish;

    end

endmodule
