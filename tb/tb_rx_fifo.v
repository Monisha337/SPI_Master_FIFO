
`timescale 1ns / 1ps

module tb_rx_fifo;

    parameter DATA_WIDTH = 8;
    parameter ADDR_WIDTH = 4;
    parameter DEPTH = (1 << ADDR_WIDTH);

    reg clk;
    reg rst_n;
    reg wr_en;
    reg rd_en;
    reg [DATA_WIDTH-1:0] data_in;

    wire [DATA_WIDTH-1:0] data_out;
    wire full;
    wire empty;
    wire overflow;
    wire underflow;
    wire [ADDR_WIDTH:0] occupancy;

    integer i;
    integer errors;

    // Reference model for randomized verification
    reg [DATA_WIDTH-1:0] model_mem [0:DEPTH-1];

    integer head;
    integer tail;
    integer model_count;

    integer random_choice;
    reg [DATA_WIDTH-1:0] random_data;

    reg model_rd_accept;
    reg model_wr_accept;
    reg model_was_full;
    reg model_was_empty;

    reg expected_overflow;
    reg expected_underflow;
    reg [DATA_WIDTH-1:0] expected_data;

    // DUT
    rx_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .data_in(data_in),
        .data_out(data_out),
        .full(full),
        .empty(empty),
        .overflow(overflow),
        .underflow(underflow),
        .occupancy(occupancy)
    );

    // Clock: 10 ns period
    always #5 clk = ~clk;

    // Reset task
    task reset_fifo;
        begin
            @(negedge clk);
            rst_n = 0;
            wr_en = 0;
            rd_en = 0;
            data_in = 0;

            repeat (2) @(posedge clk);

            @(negedge clk);
            rst_n = 1;
            #1;
        end
    endtask

    // Write one byte
    task write_byte;
        input [DATA_WIDTH-1:0] value;
        begin
            @(negedge clk);
            data_in = value;
            wr_en = 1;
            rd_en = 0;

            @(posedge clk);
            #1;
            wr_en = 0;
        end
    endtask

    // Read one byte and check its value
    task read_check;
        input [DATA_WIDTH-1:0] expected;
        begin
            @(negedge clk);
            rd_en = 1;
            wr_en = 0;

            @(posedge clk);
            #1;

            if (data_out !== expected) begin
                $display("ERROR: Expected %h, received %h",
                         expected, data_out);
                errors = errors + 1;
            end

            rd_en = 0;
        end
    endtask

    initial begin

        clk = 0;
        rst_n = 0;
        wr_en = 0;
        rd_en = 0;
        data_in = 0;
        errors = 0;

        $display("------------------------------------");
        $display("       RX FIFO VERIFICATION");
        $display("------------------------------------");

        // TEST 1: Reset
        $display("TEST 1: Reset verification");
        reset_fifo();

        if (empty !== 1 || full !== 0 || occupancy !== 0 ||
            overflow !== 0 || underflow !== 0) begin
            $display("TEST 1 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 1 PASSED");

        // TEST 2: Empty detection
        $display("TEST 2: Empty detection");

        if (empty !== 1 || occupancy !== 0) begin
            $display("TEST 2 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 2 PASSED");

        // TEST 3: Single write and read
        $display("TEST 3: Single write and read");

        write_byte(8'hA5);

        if (empty !== 0 || occupancy !== 1) begin
            $display("TEST 3 FAILED: Write status incorrect");
            errors = errors + 1;
        end
        else begin
            read_check(8'hA5);

            if (empty !== 1 || occupancy !== 0) begin
                $display("TEST 3 FAILED: Read status incorrect");
                errors = errors + 1;
            end
            else
                $display("TEST 3 PASSED");
        end

        // TEST 4: Multiple writes and FIFO order
        $display("TEST 4: Multiple writes and FIFO order");

        write_byte(8'h11);
        write_byte(8'h22);
        write_byte(8'h33);
        write_byte(8'h44);

        read_check(8'h11);
        read_check(8'h22);
        read_check(8'h33);
        read_check(8'h44);

        if (empty !== 1 || occupancy !== 0) begin
            $display("TEST 4 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 4 PASSED");

        // TEST 5: Fill FIFO completely
        $display("TEST 5: FIFO full condition");

        for (i = 0; i < DEPTH; i = i + 1)
            write_byte(i);

        if (full !== 1 || occupancy !== DEPTH) begin
            $display("TEST 5 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 5 PASSED");

        // TEST 6: Overflow attempt
        $display("TEST 6: Overflow condition");

        write_byte(8'hEE);

        if (overflow !== 1 || full !== 1) begin
            $display("TEST 6 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 6 PASSED");

        // TEST 7: Read all FIFO entries
        $display("TEST 7: Read all entries");

        for (i = 0; i < DEPTH; i = i + 1)
            read_check(i);

        if (empty !== 1 || occupancy !== 0) begin
            $display("TEST 7 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 7 PASSED");

        // TEST 8: Underflow attempt
        $display("TEST 8: Underflow condition");

        @(negedge clk);
        rd_en = 1;
        wr_en = 0;

        @(posedge clk);
        #1;

        if (underflow !== 1 || empty !== 1) begin
            $display("TEST 8 FAILED");
            errors = errors + 1;
        end
        else
            $display("TEST 8 PASSED");

        rd_en = 0;

        // TEST 9: Simultaneous read and write
        $display("TEST 9: Simultaneous read and write");

        reset_fifo();

        write_byte(8'hA1);
        write_byte(8'hB2);

        @(negedge clk);
        wr_en = 1;
        rd_en = 1;
        data_in = 8'hC3;

        @(posedge clk);
        #1;

        if (data_out !== 8'hA1 || occupancy !== 2) begin
            $display("TEST 9 FAILED: Simultaneous operation error");
            errors = errors + 1;
        end
        else begin
            $display("Simultaneous read/write operation verified");
        end

        wr_en = 0;
        rd_en = 0;

        read_check(8'hB2);
        read_check(8'hC3);

        if (empty !== 1 || occupancy !== 0) begin
            $display("TEST 9 FAILED: Final FIFO status incorrect");
            errors = errors + 1;
        end
        else
            $display("TEST 9 PASSED");

        // TEST 10: Randomized verification with reference model
        $display("TEST 10: Randomized FIFO verification");

        reset_fifo();

        head = 0;
        tail = 0;
        model_count = 0;

        for (i = 0; i < 200; i = i + 1) begin

            @(negedge clk);

            random_choice = $random;
            random_data = $random;

            wr_en = random_choice & 1;
            rd_en = (random_choice >> 1) & 1;
            data_in = random_data;

            // Capture FIFO state before the active clock edge
            model_was_full = (model_count == DEPTH);
            model_was_empty = (model_count == 0);

            model_rd_accept = rd_en && !model_was_empty;
            model_wr_accept = wr_en &&
                              (!model_was_full || model_rd_accept);

            expected_overflow = wr_en &&
                                model_was_full &&
                                !model_rd_accept;

            expected_underflow = rd_en && model_was_empty;

            if (model_rd_accept)
                expected_data = model_mem[head];

            @(posedge clk);
            #1;

            // Check read data
            if (model_rd_accept) begin
                if (data_out !== expected_data) begin
                    $display("ERROR at random cycle %0d: Expected %h, got %h",
                             i, expected_data, data_out);
                    errors = errors + 1;
                end
            end

            // Check registered error flags
            if (overflow !== expected_overflow) begin
                $display("ERROR at random cycle %0d: Overflow mismatch", i);
                errors = errors + 1;
            end

            if (underflow !== expected_underflow) begin
                $display("ERROR at random cycle %0d: Underflow mismatch", i);
                errors = errors + 1;
            end

            // Update reference model after checking read data
            if (model_rd_accept) begin
                head = (head + 1) % DEPTH;
                model_count = model_count - 1;
            end

            if (model_wr_accept) begin
                model_mem[tail] = random_data;
                tail = (tail + 1) % DEPTH;
                model_count = model_count + 1;
            end

            // Check FIFO status against reference model
            if (occupancy !== model_count) begin
                $display("ERROR at random cycle %0d: Occupancy mismatch", i);
                errors = errors + 1;
            end

            if (full !== (model_count == DEPTH)) begin
                $display("ERROR at random cycle %0d: Full flag mismatch", i);
                errors = errors + 1;
            end

            if (empty !== (model_count == 0)) begin
                $display("ERROR at random cycle %0d: Empty flag mismatch", i);
                errors = errors + 1;
            end

        end

        // Drain remaining reference-model data
        wr_en = 0;

        while (model_count > 0) begin

            @(negedge clk);
            rd_en = 1;
            expected_data = model_mem[head];

            @(posedge clk);
            #1;

            if (data_out !== expected_data) begin
                $display("ERROR during final drain: Expected %h, got %h",
                         expected_data, data_out);
                errors = errors + 1;
            end

            head = (head + 1) % DEPTH;
            model_count = model_count - 1;

            if (occupancy !== model_count) begin
                $display("ERROR during final drain: Occupancy mismatch");
                errors = errors + 1;
            end
        end

        rd_en = 0;

        if (empty !== 1 || occupancy !== 0) begin
            $display("TEST 10 FAILED: FIFO did not drain correctly");
            errors = errors + 1;
        end

        if (errors == 0) begin
            $display("------------------------------------");
            $display("ALL 10 RX FIFO TESTS PASSED!");
            $display("------------------------------------");
        end
        else begin
            $display("------------------------------------");
            $display("RX FIFO VERIFICATION FAILED");
            $display("Total errors = %0d", errors);
            $display("------------------------------------");
        end

        $finish;
    end

endmodule
