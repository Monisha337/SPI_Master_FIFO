
`timescale 1ns / 1ps

module tb_tx_fifo;

    // Parameters
    parameter DATA_WIDTH = 8;
    parameter ADDR_WIDTH = 4;
    parameter DEPTH = (1 << ADDR_WIDTH);

    // DUT inputs
    reg clk;
    reg rst_n;
    reg wr_en;
    reg rd_en;
    reg [DATA_WIDTH-1:0] data_in;

    // DUT outputs
    wire [DATA_WIDTH-1:0] data_out;
    wire full;
    wire empty;
    wire overflow;
    wire underflow;
    wire [ADDR_WIDTH:0] occupancy;

    // Test 10: Randomized verification scoreboard

reg [DATA_WIDTH-1:0] rand_model_mem [0:DEPTH-1];

integer rand_head;
integer rand_tail;
integer rand_count;
integer rand_i;
integer rand_choice;

reg [DATA_WIDTH-1:0] rand_expected;
reg [DATA_WIDTH-1:0] rand_data;

    integer i;

    // Instantiate TX FIFO
    tx_fifo #(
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

    // Generate clock: 10 ns period
    always #5 clk = ~clk;


    // Write task
    task write_word;
        input [DATA_WIDTH-1:0] data;
        begin

            @(negedge clk);

            wr_en = 1'b1;
            data_in = data;

            @(posedge clk);
            #1;

            wr_en = 1'b0;

        end
    endtask


    // Read task
    task read_word;
        input [DATA_WIDTH-1:0] expected;
        begin

            @(negedge clk);

            rd_en = 1'b1;

            @(posedge clk);
            #1;

            if (data_out !== expected) begin

                $display("FAIL: Expected %h, Received %h",
                         expected, data_out);

                $finish;

            end

            rd_en = 1'b0;

        end
    endtask


    
task test_10_randomized;

begin
    $display("\n======================================");
    $display("TEST 10: RANDOMIZED FIFO VERIFICATION");
    $display("======================================");

    // Reset FIFO
    rst_n = 0;
    wr_en = 0;
    rd_en = 0;
    data_in = 0;

    rand_head  = 0;
    rand_tail  = 0;
    rand_count = 0;

    repeat(2) @(posedge clk);
    @(negedge clk);
    rst_n = 1;

    // Perform 100 randomized transactions
    for (rand_i = 0; rand_i < 100; rand_i = rand_i + 1)
    begin
        @(negedge clk);

        rand_choice = $random;

        wr_en = 0;
        rd_en = 0;

        // Random write operation
        if (((rand_choice & 1) == 0) &&
            (rand_count < DEPTH))
        begin
            rand_data = $random;
            data_in = rand_data;
            wr_en = 1;

            @(posedge clk);
            #1;

            rand_model_mem[rand_tail] = rand_data;

            if (rand_tail == DEPTH-1)
                rand_tail = 0;
            else
                rand_tail = rand_tail + 1;

            rand_count = rand_count + 1;

            $display("WRITE: Data = %h, Count = %0d",
                     rand_data, rand_count);
        end

        // Random read operation
        else if (rand_count > 0)
        begin
            rand_expected = rand_model_mem[rand_head];
            rd_en = 1;

            @(posedge clk);
            #1;

            if (data_out !== rand_expected)
            begin
                $display("TEST 10 FAILED!");
                $display("Expected = %h, Actual = %h",
                         rand_expected, data_out);
                $finish;
            end

            if (rand_head == DEPTH-1)
                rand_head = 0;
            else
                rand_head = rand_head + 1;

            rand_count = rand_count - 1;

            $display("READ: Data = %h, Count = %0d",
                     data_out, rand_count);
        end

        // FIFO empty: perform a write instead
        else
        begin
            rand_data = $random;
            data_in = rand_data;
            wr_en = 1;

            @(posedge clk);
            #1;

            rand_model_mem[rand_tail] = rand_data;

            if (rand_tail == DEPTH-1)
                rand_tail = 0;
            else
                rand_tail = rand_tail + 1;

            rand_count = rand_count + 1;
        end

        // Check FIFO status
        if (occupancy !== rand_count)
        begin
            $display("TEST 10 FAILED: Occupancy mismatch");
            $display("Expected = %0d, Actual = %0d",
                     rand_count, occupancy);
            $finish;
        end

        if (empty !== (rand_count == 0))
        begin
            $display("TEST 10 FAILED: Empty flag mismatch");
            $finish;
        end

        if (full !== (rand_count == DEPTH))
        begin
            $display("TEST 10 FAILED: Full flag mismatch");
            $finish;
        end
    end

    // Disable operations
    @(negedge clk);
    wr_en = 0;
    rd_en = 0;

    // Drain remaining FIFO contents
    while (rand_count > 0)
    begin
        @(negedge clk);

        rand_expected = rand_model_mem[rand_head];
        rd_en = 1;

        @(posedge clk);
        #1;

        if (data_out !== rand_expected)
        begin
            $display("TEST 10 FAILED during final drain!");
            $display("Expected = %h, Actual = %h",
                     rand_expected, data_out);
            $finish;
        end

        if (rand_head == DEPTH-1)
            rand_head = 0;
        else
            rand_head = rand_head + 1;

        rand_count = rand_count - 1;
    end

    @(negedge clk);
    rd_en = 0;

    if (empty && (occupancy == 0))
        $display("TEST 10 PASSED: Randomized verification successful!");
    else
    begin
        $display("TEST 10 FAILED: FIFO did not become empty!");
        $finish;
    end

    $display("All randomized transactions verified.");
    $display("======================================");

end

endtask


    // Main test sequence
    initial begin

        // Initialize signals
        clk     = 0;
        rst_n   = 0;
        wr_en   = 0;
        rd_en   = 0;
        data_in = 0;

        // Release reset
        #12;
        rst_n = 1;

        @(posedge clk);
        #1;

        $display("--------------------------------");
        $display("STARTING TX FIFO VERIFICATION");
        $display("--------------------------------");


        // TEST 1: Basic write and read
        $display("TEST 1: Basic write/read");

        write_word(8'hA5);
        read_word(8'hA5);

        if (!empty) begin
            $display("FAIL: FIFO should be empty");
            $finish;
        end

        $display("TEST 1 PASSED");


        // TEST 2: FIFO ordering
        $display("TEST 2: FIFO ordering");

        write_word(8'h11);
        write_word(8'h22);
        write_word(8'h33);

        read_word(8'h11);
        read_word(8'h22);
        read_word(8'h33);

        $display("TEST 2 PASSED");


        // TEST 3: Fill FIFO completely
        $display("TEST 3: FIFO full condition");

        for (i = 0; i < DEPTH; i = i + 1)
            write_word(i);

        if (!full || occupancy != DEPTH) begin

            $display("FAIL: FIFO full detection error");
            $finish;

        end

        $display("TEST 3 PASSED");


        // TEST 4: Overflow protection
        $display("TEST 4: Overflow protection");

        @(negedge clk);

        wr_en = 1'b1;
        data_in = 8'hFF;

        @(posedge clk);
        #1;

        if (!overflow) begin

            $display("FAIL: Overflow not detected");
            $finish;

        end

        wr_en = 1'b0;

        $display("TEST 4 PASSED");


        // TEST 5: Read all FIFO entries
        $display("TEST 5: FIFO empty condition");

        for (i = 0; i < DEPTH; i = i + 1)
            read_word(i);

        if (!empty || occupancy != 0) begin

            $display("FAIL: FIFO empty detection error");
            $finish;

        end

        $display("FIFO empty condition verified");


        // TEST 5B: Underflow protection
        @(negedge clk);

        rd_en = 1'b1;

        @(posedge clk);
        #1;

        if (!underflow) begin

            $display("FAIL: Underflow not detected");
            $finish;

        end

        rd_en = 1'b0;

        $display("TEST 5 PASSED");


        // TEST 6: Simultaneous read and write
        $display("TEST 6: Simultaneous read/write");

        write_word(8'hA1);
        write_word(8'hB2);

        @(negedge clk);

        wr_en = 1'b1;
        rd_en = 1'b1;
        data_in = 8'hC3;

        @(posedge clk);
        #1;

        if (data_out !== 8'hA1) begin

            $display("FAIL: Simultaneous read/write error");
            $finish;

        end

        if (occupancy != 2) begin

            $display("FAIL: Occupancy error");
            $finish;

        end

        wr_en = 1'b0;
        rd_en = 1'b0;

        read_word(8'hB2);
        read_word(8'hC3);

        $display("TEST 6 PASSED");


        // TEST 7: Pointer wraparound verification
        $display("TEST 7: Pointer wraparound");

        // Reset FIFO to obtain a known pointer state
        @(negedge clk);
        rst_n = 0;
        wr_en = 0;
        rd_en = 0;

        @(posedge clk);
        #1;

        @(negedge clk);
        rst_n = 1;

        // Fill all 16 FIFO locations
        for (i = 0; i < DEPTH; i = i + 1)
            write_word(i);

        // Check write pointer after wrapping
        if (DUT.wr_ptr !== 5'b10000) begin
            $display("FAIL: Write pointer wraparound error");
            $display("Actual wr_ptr = %b", DUT.wr_ptr);
            $finish;
        end

        if (!full || occupancy != DEPTH) begin
            $display("FAIL: Full detection after write wrap");
            $finish;
        end

        $display("Write pointer wrap verified");

        // Read all 16 entries and verify FIFO ordering
        for (i = 0; i < DEPTH; i = i + 1)
            read_word(i);

        // Check read pointer after wrapping
        if (DUT.rd_ptr !== 5'b10000) begin
            $display("FAIL: Read pointer wraparound error");
            $display("Actual rd_ptr = %b", DUT.rd_ptr);
            $finish;
        end

        if (!empty || occupancy != 0) begin
            $display("FAIL: Empty detection after read wrap");
            $finish;
        end

        $display("Read pointer wrap verified");

        // Verify another write/read after wraparound
        write_word(8'hD5);
        read_word(8'hD5);

        if (DUT.wr_ptr !== 5'b10001 ||
            DUT.rd_ptr !== 5'b10001) begin
            $display("FAIL: FIFO operation after wraparound");
            $finish;
        end

        $display("FIFO operation after wrap verified");
        $display("TEST 7 PASSED");


        // TEST 8: Reset during FIFO operation
        $display("TEST 8: Reset during FIFO operation");

        // Write three words
        write_word(8'h11);
        write_word(8'h22);
        write_word(8'h33);

        // Read one word to advance read pointer
        read_word(8'h11);

        // FIFO should contain two words
        if (occupancy != 2) begin
            $display("FAIL: Incorrect occupancy before reset");
            $finish;
        end

        // Assert reset while FIFO contains data
        @(negedge clk);
        rst_n = 0;
        wr_en = 0;
        rd_en = 0;

        // Wait for reset to take effect
        @(posedge clk);
        #1;

        // Verify pointers and occupancy
        if (DUT.wr_ptr !== 0 ||
            DUT.rd_ptr !== 0 ||
            DUT.count  !== 0) begin
            $display("FAIL: FIFO pointers/count not reset");
            $finish;
        end

        // Verify status flags
        if (empty !== 1'b1 ||
            full !== 1'b0 ||
            overflow !== 1'b0 ||
            underflow !== 1'b0 ||
            occupancy !== 0) begin
            $display("FAIL: FIFO status not reset correctly");
            $finish;
        end

        $display("FIFO reset verified");

        // Release reset
        @(negedge clk);
        rst_n = 1;

        // Verify fresh operation after reset
        write_word(8'hD5);
        read_word(8'hD5);

        if (!empty || occupancy != 0) begin
            $display("FAIL: FIFO operation after reset");
            $finish;
        end

        $display("FIFO operation after reset verified");
        $display("TEST 8 PASSED");



        // TEST 9: Boundary-condition testing
        $display("TEST 9: Boundary-condition testing");

        // ----------------------------------
        // CASE 1: Simultaneous R/W when FULL
        // ----------------------------------

        $display("CASE 1: Simultaneous R/W at FULL");

        // Reset FIFO
        @(negedge clk);
        rst_n = 0;
        wr_en = 0;
        rd_en = 0;

        @(posedge clk);
        #1;

        @(negedge clk);
        rst_n = 1;

        // Fill FIFO with 16 known data words
        for (i = 0; i < DEPTH; i = i + 1)
            write_word(8'h10 + i);

        if (!full || occupancy != DEPTH) begin
            $display("FAIL: FIFO not full before simultaneous R/W");
            $finish;
        end

        // Simultaneous read and write
        @(negedge clk);
        wr_en = 1;
        rd_en = 1;
        data_in = 8'hE1;

        @(posedge clk);
        #1;

        // Check old head data was read
        if (data_out !== 8'h10) begin
            $display("FAIL: Incorrect data read at FULL");
            $display("Expected: 10, Actual: %h", data_out);
            $finish;
        end

        // Check occupancy remains unchanged
        if (occupancy != DEPTH || !full || empty) begin
            $display("FAIL: FULL boundary occupancy error");
            $finish;
        end

        if (DUT.wr_ptr !== 5'b10001 ||
            DUT.rd_ptr !== 5'b00001) begin
            $display("FAIL: Pointer update error at FULL");
            $finish;
        end

        if (overflow || underflow) begin
            $display("FAIL: Unexpected error flags at FULL");
            $finish;
        end

        @(negedge clk);
        wr_en = 0;
        rd_en = 0;

        // Verify remaining FIFO ordering
        for (i = 1; i < DEPTH; i = i + 1)
            read_word(8'h10 + i);

        // New word must be at the tail
        read_word(8'hE1);

        $display("CASE 1 PASSED");


        // ----------------------------------
        // CASE 2: Simultaneous R/W when
        //         FIFO has ONE entry
        // ----------------------------------

        $display("CASE 2: Simultaneous R/W at NEAR EMPTY");

        // Reset FIFO
        @(negedge clk);
        rst_n = 0;

        @(posedge clk);
        #1;

        @(negedge clk);
        rst_n = 1;

        // Insert one word
        write_word(8'hA5);

        // Simultaneous read and write
        @(negedge clk);
        wr_en = 1;
        rd_en = 1;
        data_in = 8'h5A;

        @(posedge clk);
        #1;

        // Old word must be read
        if (data_out !== 8'hA5) begin
            $display("FAIL: Incorrect data at NEAR EMPTY");
            $finish;
        end

        // Occupancy must remain one
        if (occupancy != 1 || empty || full) begin
            $display("FAIL: NEAR EMPTY occupancy error");
            $finish;
        end

        if (overflow || underflow) begin
            $display("FAIL: Unexpected error flags at NEAR EMPTY");
            $finish;
        end

        @(negedge clk);
        wr_en = 0;
        rd_en = 0;

        // New word must remain in FIFO
        read_word(8'h5A);

        $display("CASE 2 PASSED");


        // ----------------------------------
        // CASE 3: Simultaneous R/W when
        //         FIFO is PARTIALLY FULL
        // ----------------------------------

        $display("CASE 3: Simultaneous R/W at PARTIAL OCCUPANCY");

        // Reset FIFO
        @(negedge clk);
        rst_n = 0;

        @(posedge clk);
        #1;

        @(negedge clk);
        rst_n = 1;

        // Insert three words
        write_word(8'h31);
        write_word(8'h32);
        write_word(8'h33);

        // Simultaneous read and write
        @(negedge clk);
        wr_en = 1;
        rd_en = 1;
        data_in = 8'h34;

        @(posedge clk);
        #1;

        if (data_out !== 8'h31) begin
            $display("FAIL: Incorrect partial FIFO read");
            $finish;
        end

        if (occupancy != 3 || empty || full) begin
            $display("FAIL: Partial occupancy error");
            $finish;
        end

        if (overflow || underflow) begin
            $display("FAIL: Unexpected error flags at PARTIAL");
            $finish;
        end

        @(negedge clk);
        wr_en = 0;
        rd_en = 0;

        // Verify FIFO ordering after simultaneous operation
        read_word(8'h32);
        read_word(8'h33);
        read_word(8'h34);

        $display("CASE 3 PASSED");

        $display("TEST 9 PASSED");


        // TEST 10: Randomized FIFO Verification
test_10_randomized();

// Simulation complete
$display("--------------------------------");
$display("ALL 10 TX FIFO TESTS PASSED");
$display("ALL TESTS COMPLETED SUCCESSFULLY");
$display("--------------------------------");

$finish;
    end

endmodule
