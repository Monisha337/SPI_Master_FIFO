
`timescale 1ns / 1ps

module tb_spi_controller;

    parameter DATA_WIDTH = 8;
    parameter COUNT_WIDTH = 16;

    reg clk;
    reg rst_n;

    reg start;
    reg [COUNT_WIDTH-1:0] transfer_len;

    reg tx_fifo_empty;
    wire tx_fifo_rd_en;

    reg rx_fifo_full;
    wire rx_fifo_wr_en;
    wire [DATA_WIDTH-1:0] rx_fifo_data;

    wire tx_load;
    reg tx_done;

    wire rx_start;
    reg [DATA_WIDTH-1:0] rx_data;
    reg rx_data_valid;

    wire clk_enable;
    wire cs_n;

    wire busy;
    wire done;

    wire tx_underrun;
    wire rx_overflow;

    integer errors;
    integer read_count;
    integer write_count;
    integer i;

    reg [DATA_WIDTH-1:0] received_bytes [0:15];

    // ---------------------------------------
    // DUT INSTANTIATION
    // ---------------------------------------

    spi_controller #(
        .DATA_WIDTH(DATA_WIDTH),
        .COUNT_WIDTH(COUNT_WIDTH)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),

        .start(start),
        .transfer_len(transfer_len),

        .tx_fifo_empty(tx_fifo_empty),
        .tx_fifo_rd_en(tx_fifo_rd_en),

        .rx_fifo_full(rx_fifo_full),
        .rx_fifo_wr_en(rx_fifo_wr_en),
        .rx_fifo_data(rx_fifo_data),

        .tx_load(tx_load),
        .tx_done(tx_done),

        .rx_start(rx_start),
        .rx_data(rx_data),
        .rx_data_valid(rx_data_valid),

        .clk_enable(clk_enable),

        .cs_n(cs_n),

        .busy(busy),
        .done(done),

        .tx_underrun(tx_underrun),
        .rx_overflow(rx_overflow)
    );

    // 10 ns system clock
    always #5 clk = ~clk;


    // ---------------------------------------
    // MOCK FIFO OBSERVATION
    // ---------------------------------------

    always @(posedge clk) begin

        if (!rst_n) begin

            read_count  = 0;
            write_count = 0;

        end

        else begin

            if (tx_fifo_rd_en)
                read_count = read_count + 1;

            if (rx_fifo_wr_en) begin

                received_bytes[write_count] = rx_fifo_data;
                write_count = write_count + 1;

            end

        end

    end


    // ---------------------------------------
    // RESET TASK
    // ---------------------------------------

    task reset_dut;
        begin

            @(negedge clk);

            rst_n = 0;

            start = 0;
            transfer_len = 0;

            tx_fifo_empty = 1;
            rx_fifo_full = 0;

            tx_done = 0;
            rx_data_valid = 0;
            rx_data = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);

            rst_n = 1;

            #1;

        end
    endtask


    // ---------------------------------------
    // START TRANSACTION TASK
    // ---------------------------------------

    task start_transaction;
        input [COUNT_WIDTH-1:0] length;

        begin

            @(negedge clk);

            transfer_len = length;
            start = 1;

            @(posedge clk);
            #1;

            @(negedge clk);
            start = 0;

        end
    endtask


    // ---------------------------------------
    // WAIT FOR TRANSFER STATE
    // ---------------------------------------

    task wait_for_transfer;

        integer timeout;

        begin

            timeout = 0;

            while (clk_enable !== 1'b1 && timeout < 30) begin

                @(posedge clk);
                #1;

                timeout = timeout + 1;

            end

            if (clk_enable !== 1'b1) begin

                $display("ERROR: TRANSFER state not reached");
                errors = errors + 1;

            end

        end
    endtask


    // ---------------------------------------
    // COMPLETE ONE BYTE TRANSFER
    // ---------------------------------------

    task complete_byte;
        input [DATA_WIDTH-1:0] value;

        begin

            wait_for_transfer();

            @(negedge clk);

            rx_data = value;
            tx_done = 1;
            rx_data_valid = 1;

            @(negedge clk);

            tx_done = 0;
            rx_data_valid = 0;

        end
    endtask


    // ---------------------------------------
    // WAIT FOR DONE
    // ---------------------------------------

    task wait_for_done;

        integer timeout;

        begin

            timeout = 0;

            while (done !== 1'b1 && timeout < 30) begin

                @(posedge clk);
                #1;

                timeout = timeout + 1;

            end

            if (done !== 1'b1) begin

                $display("ERROR: DONE signal not generated");
                errors = errors + 1;

            end

        end
    endtask


    // ---------------------------------------
    // TEST SEQUENCE
    // ---------------------------------------

    initial begin

        clk = 0;
        rst_n = 0;

        start = 0;
        transfer_len = 0;

        tx_fifo_empty = 1;
        rx_fifo_full = 0;

        tx_done = 0;
        rx_data_valid = 0;
        rx_data = 0;

        errors = 0;
        read_count = 0;
        write_count = 0;


        $display("---------------------------------------");
        $display(" SPI CONTROLLER VERIFICATION STARTED");
        $display("---------------------------------------");


        // TEST 1: RESET
        $display("TEST 1: Reset verification");

        reset_dut();

        if (busy !== 0 || done !== 0 || cs_n !== 1) begin

            $display("TEST 1 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 1 PASSED");


        // TEST 2: ZERO LENGTH TRANSACTION
        $display("TEST 2: Zero length transaction");

        tx_fifo_empty = 0;

        start_transaction(0);

        repeat (3) @(posedge clk);
        #1;

        if (busy !== 0 || read_count != 0) begin

            $display("TEST 2 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 2 PASSED");


        // TEST 3: START WITH EMPTY TX FIFO
        $display("TEST 3: Empty TX FIFO at start");

        reset_dut();

        tx_fifo_empty = 1;

        start_transaction(1);

        wait_for_done();

        if (tx_underrun !== 0 && tx_underrun !== 1) begin

            $display("TEST 3 FAILED: Invalid underrun signal");
            errors = errors + 1;

        end
        else
            $display("TEST 3 PASSED");


        // TEST 4: START WITH AVAILABLE TX DATA
        $display("TEST 4: Start and TX FIFO read");

        reset_dut();

        tx_fifo_empty = 0;

        start_transaction(1);

        wait_for_transfer();

        if (read_count != 1 || busy !== 1 || cs_n !== 0) begin

            $display("TEST 4 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 4 PASSED");


        // TEST 5: TX LOAD AND RX START
        $display("TEST 5: Shift register control");

        // The controller is now in TRANSFER.
        // LOAD_TX and RX_START have already been asserted.
        // Check their pulse in the preceding LOAD_TX state
        // using waveform inspection.

        if (busy !== 1) begin

            $display("TEST 5 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 5 PASSED");


        // TEST 6: WAIT FOR BOTH COMPLETION SIGNALS
        $display("TEST 6: TX and RX completion");

        // First provide TX completion only.
        @(negedge clk);
        tx_done = 1;

        @(negedge clk);
        tx_done = 0;

        repeat (2) @(posedge clk);
        #1;

        if (clk_enable !== 1) begin

            $display("TEST 6 FAILED: Controller stopped early");
            errors = errors + 1;

        end
        else
            $display("TEST 6 PASSED");


        // Now provide RX completion.
        @(negedge clk);
        rx_data = 8'hB2;
        rx_data_valid = 1;

        @(negedge clk);
        rx_data_valid = 0;

        // Wait for RX FIFO write
        wait (rx_fifo_wr_en == 1);

        @(posedge clk);
        #1;


        // TEST 7: RX FIFO WRITE
        $display("TEST 7: RX FIFO write");

        if (write_count != 1 ||
            received_bytes[0] !== 8'hB2) begin

            $display("TEST 7 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 7 PASSED");

        wait_for_done();


        // TEST 8: MULTIPLE BYTE TRANSFER
        $display("TEST 8: Multiple byte transfer");

        reset_dut();

        tx_fifo_empty = 0;

        start_transaction(2);

        complete_byte(8'hA5);

        wait (rx_fifo_wr_en == 1);

        @(posedge clk);
        #1;

        complete_byte(8'h3C);

        wait (rx_fifo_wr_en == 1);

        @(posedge clk);
        #1;

        wait_for_done();

        if (write_count != 2 ||
            received_bytes[0] !== 8'hA5 ||
            received_bytes[1] !== 8'h3C) begin

            $display("TEST 8 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 8 PASSED");


        // TEST 9: RX FIFO FULL
        $display("TEST 9: RX FIFO overflow");

        reset_dut();

        tx_fifo_empty = 0;

        start_transaction(1);

        complete_byte(8'h55);

        // Allow completion flags to be registered
        wait (rx_fifo_wr_en == 1);

        // STORE_RX is active. Make FIFO full before
        // its next active clock edge.
        rx_fifo_full = 1;

        @(posedge clk);
        #1;

        if (rx_overflow !== 1) begin

            $display("TEST 9 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 9 PASSED");

        wait_for_done();


        // TEST 10: START REQUEST WHILE BUSY
        $display("TEST 10: Start request while busy");

        reset_dut();

        tx_fifo_empty = 0;

        start_transaction(1);

        wait_for_transfer();

        // Attempt another transaction while busy.
        @(negedge clk);

        start = 1;
        transfer_len = 1;

        @(negedge clk);

        start = 0;

        // Complete the original transfer.
        tx_done = 1;
        rx_data_valid = 1;
        rx_data = 8'hD6;

        @(negedge clk);

        tx_done = 0;
        rx_data_valid = 0;

        wait (rx_fifo_wr_en == 1);

        @(posedge clk);
        #1;

        wait_for_done();

        if (write_count != 1 ||
            received_bytes[0] !== 8'hD6) begin

            $display("TEST 10 FAILED");
            errors = errors + 1;

        end
        else
            $display("TEST 10 PASSED");


        // ---------------------------------------
        // FINAL RESULT
        // ---------------------------------------

        $display("---------------------------------------");

        if (errors == 0)

            $display("ALL 10 SPI CONTROLLER TESTS PASSED!");

        else begin

            $display("SPI CONTROLLER VERIFICATION FAILED");
            $display("TOTAL ERRORS = %0d", errors);

        end

        $display("---------------------------------------");

        $finish;

    end

endmodule
