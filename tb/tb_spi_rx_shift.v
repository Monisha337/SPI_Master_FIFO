
`timescale 1ns / 1ps

module tb_spi_rx_shift;

    parameter DATA_WIDTH = 8;

    reg clk;
    reg rst_n;

    reg start;
    reg miso;
    reg sample_tick;

    wire [DATA_WIDTH-1:0] data_out;
    wire data_valid;
    wire busy;

    integer errors;
    integer i;

    // DUT instantiation
    spi_rx_shift #(
        .DATA_WIDTH(DATA_WIDTH)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .miso(miso),
        .sample_tick(sample_tick),
        .data_out(data_out),
        .data_valid(data_valid),
        .busy(busy)
    );

    // 10 ns system clock
    always #5 clk = ~clk;


    // Reset task
    task reset_dut;
        begin
            @(negedge clk);

            rst_n = 0;
            start = 0;
            miso = 0;
            sample_tick = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);
            rst_n = 1;

            #1;
        end
    endtask


    // Start reception
    task start_rx;
        begin
            @(negedge clk);

            start = 1;

            @(posedge clk);
            #1;

            start = 0;
        end
    endtask


    // Send one serial bit to MISO
    task sample_bit;
        input bit_value;

        begin
            @(negedge clk);

            miso = bit_value;
            sample_tick = 1;

            @(posedge clk);
            #1;

            sample_tick = 0;
        end
    endtask


    // Send one complete byte, MSB first
    task send_byte;
        input [DATA_WIDTH-1:0] value;

        integer j;

        begin
            for (j = DATA_WIDTH-1; j >= 0; j = j-1) begin
                sample_bit(value[j]);
            end
        end
    endtask


    initial begin

        clk = 0;
        rst_n = 0;

        start = 0;
        miso = 0;
        sample_tick = 0;

        errors = 0;

        $display("----------------------------------------");
        $display("    SPI RX SHIFT REGISTER VERIFICATION");
        $display("----------------------------------------");


        // TEST 1: Reset verification
        $display("TEST 1: Reset verification");

        reset_dut();

        if (busy !== 0 ||
            data_valid !== 0 ||
            data_out !== 0) begin

            $display("TEST 1 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 1 PASSED");


        // TEST 2: Sample tick while idle
        $display("TEST 2: Sampling while idle");

        sample_bit(1'b1);

        if (busy !== 0 ||
            data_valid !== 0 ||
            data_out !== 0) begin

            $display("TEST 2 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 2 PASSED");


        // TEST 3: Start reception
        $display("TEST 3: Start reception");

        start_rx();

        if (busy !== 1 || data_valid !== 0) begin

            $display("TEST 3 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 3 PASSED");


        // TEST 4: Receive one complete byte
        $display("TEST 4: MSB-first byte reception");

        send_byte(8'hB2);

        if (data_out !== 8'hB2) begin

            $display("TEST 4 FAILED: Expected B2, Got %h",
                     data_out);

            errors = errors + 1;

        end
        else
            $display("TEST 4 PASSED");


        // TEST 5: Data valid after reception
        $display("TEST 5: Data valid indication");

        if (data_valid !== 1) begin

            $display("TEST 5 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 5 PASSED");


        // TEST 6: Busy clears after reception
        $display("TEST 6: Busy status after reception");

        if (busy !== 0) begin

            $display("TEST 6 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 6 PASSED");


        // TEST 7: Data valid is one-cycle pulse
        $display("TEST 7: Data valid pulse duration");

        @(posedge clk);
        #1;

        if (data_valid !== 0) begin

            $display("TEST 7 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 7 PASSED");


        // TEST 8: Reset during active reception
        $display("TEST 8: Reset during reception");

        start_rx();

        sample_bit(1'b1);
        sample_bit(1'b0);

        reset_dut();

        if (busy !== 0 ||
            data_valid !== 0 ||
            data_out !== 0) begin

            $display("TEST 8 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 8 PASSED");


        // TEST 9: Receive multiple bytes consecutively
        $display("TEST 9: Multiple byte reception");

        start_rx();
        send_byte(8'hA5);

        if (data_out !== 8'hA5 || data_valid !== 1) begin

            $display("TEST 9 FAILED: First byte");
            errors = errors + 1;

        end

        // Allow data_valid to clear
        @(posedge clk);
        #1;

        start_rx();
        send_byte(8'h3C);

        if (data_out !== 8'h3C || data_valid !== 1) begin

            $display("TEST 9 FAILED: Second byte");
            errors = errors + 1;

        end
        else
            $display("TEST 9 PASSED");


        // TEST 10: Ignore start request while busy
        $display("TEST 10: Start request while busy");

        // Clear previous data_valid
        @(posedge clk);
        #1;

        start_rx();

        // Receive first two bits of 8'hD6
        sample_bit(1'b1);
        sample_bit(1'b1);

        // Attempt another start while busy
        @(negedge clk);

        start = 1;

        @(posedge clk);
        #1;

        start = 0;

        // Complete original byte: 11010110
        sample_bit(1'b0);
        sample_bit(1'b1);
        sample_bit(1'b0);
        sample_bit(1'b1);
        sample_bit(1'b1);
        sample_bit(1'b0);

        if (data_out !== 8'hD6 ||
            data_valid !== 1 ||
            busy !== 0) begin

            $display("TEST 10 FAILED: Expected D6, Got %h",
                     data_out);

            errors = errors + 1;

        end
        else
            $display("TEST 10 PASSED");


        // Final result
        $display("----------------------------------------");

        if (errors == 0) begin

            $display("ALL 10 SPI RX SHIFT REGISTER TESTS PASSED!");

        end

        else begin

            $display("SPI RX SHIFT REGISTER VERIFICATION FAILED");
            $display("Total errors = %0d", errors);

        end

        $display("----------------------------------------");

        $finish;

    end

endmodule
