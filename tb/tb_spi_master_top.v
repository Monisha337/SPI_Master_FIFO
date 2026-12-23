`timescale 1ns / 1ps

module tb_spi_master_top;

// =========================================
    // PARAMETERS
    // =========================================

parameter DATA_WIDTH = 8;
    parameter COUNT_WIDTH = 16;
    parameter DIV_WIDTH = 16;

// =========================================
    // TESTBENCH SIGNALS
    // =========================================

reg clk;
    reg rst_n;

reg start;
    reg [COUNT_WIDTH-1:0] transfer_len;

reg [DIV_WIDTH-1:0] clk_div;
    reg cpol;
    reg cpha;

reg tx_wr_en;
    reg [DATA_WIDTH-1:0] tx_data_in;

wire tx_full;
    wire tx_empty;

reg rx_rd_en;
    wire [DATA_WIDTH-1:0] rx_data_out;

wire rx_full;
    wire rx_empty;

wire MISO;
    wire MOSI;
    wire SCLK;
    wire CS_n;

wire busy;
    wire done;

wire tx_underrun;
    wire rx_overflow;
    wire tx_overflow;
    wire tx_underflow;
    wire rx_underflow;

    integer timeout_count;

reg [DATA_WIDTH-1:0] received_data_1;
    reg [DATA_WIDTH-1:0] received_data_2;

// =========================================
    // LOOPBACK CONNECTION
    // =========================================

// Connect MOSI directly to MISO
    assign MISO = MOSI;

// =========================================
    // DUT INSTANTIATION
    // =========================================

spi_master_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .FIFO_ADDR_WIDTH(4),
        .COUNT_WIDTH(COUNT_WIDTH),
        .DIV_WIDTH(DIV_WIDTH)
    ) DUT (

.clk(clk),
        .rst_n(rst_n),

.start(start),
        .transfer_len(transfer_len),

.clk_div(clk_div),
        .cpol(cpol),
        .cpha(cpha),

.tx_wr_en(tx_wr_en),
        .tx_data_in(tx_data_in),

.tx_full(tx_full),
        .tx_empty(tx_empty),

.rx_rd_en(rx_rd_en),
        .rx_data_out(rx_data_out),

.rx_full(rx_full),
        .rx_empty(rx_empty),

.MISO(MISO),
        .MOSI(MOSI),
        .SCLK(SCLK),
        .CS_n(CS_n),

.busy(busy),
        .done(done),

.tx_underrun(tx_underrun),
        .rx_overflow(rx_overflow),

.tx_overflow(tx_overflow),
        .tx_underflow(tx_underflow),
        .rx_underflow(rx_underflow)
    );

// =========================================
    // SYSTEM CLOCK GENERATION
    // =========================================

initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

// =========================================
    // TASK: WRITE TX FIFO
    // =========================================

task write_tx_fifo;
        input [DATA_WIDTH-1:0] data;

        begin

            @(negedge clk);

tx_wr_en = 1;
            tx_data_in = data;

            @(negedge clk);

tx_wr_en = 0;
            tx_data_in = 0;

        end

    endtask

// =========================================
    // TASK: READ RX FIFO
    // =========================================

task read_rx_fifo;
        output [DATA_WIDTH-1:0] data;

        begin

            @(negedge clk);

            rx_rd_en = 1;

// FIFO read is synchronous
            @(posedge clk);

            #1;

            data = rx_data_out;

            @(negedge clk);

            rx_rd_en = 0;

        end

    endtask

// =========================================
    // MAIN TEST SEQUENCE
    // =========================================

    initial begin

$display("");
        $display("======================================");
        $display(" SPI MASTER TOP MODULE VERIFICATION");
        $display("======================================");

// -------------------------------------
        // INITIALIZATION
        // -------------------------------------

        rst_n = 0;

start = 0;
        transfer_len = 0;

        clk_div = 2;

cpol = 0;
        cpha = 0;

tx_wr_en = 0;
        tx_data_in = 0;

        rx_rd_en = 0;

received_data_1 = 0;
        received_data_2 = 0;

// -------------------------------------
        // TEST 1: RESET
        // -------------------------------------

        $display("\nTEST 1: Reset operation");

        repeat (5) @(posedge clk);

@(negedge clk);
        rst_n = 1;

        repeat (2) @(posedge clk);

if (tx_empty && rx_empty && CS_n) begin
            $display("TEST 1 PASSED");
        end
        else begin
            $fatal(1, "TEST 1 FAILED");
        end

// -------------------------------------
        // TEST 2: TX FIFO WRITE
        // -------------------------------------

        $display("\nTEST 2: TX FIFO write");

write_tx_fifo(8'hA5);
        write_tx_fifo(8'h3C);

if (!tx_empty && !tx_full) begin
            $display("TEST 2 PASSED");
        end
        else begin
            $fatal(1, "TEST 2 FAILED");
        end

// -------------------------------------
        // TEST 3: SPI TRANSACTION
        // -------------------------------------

        $display("\nTEST 3: SPI transaction");

        transfer_len = 2;

@(negedge clk);
        start = 1;

@(negedge clk);
        start = 0;

// Wait for done pulse
        // Sample at negative edge to avoid
        // missing the registered done pulse.

        timeout_count = 0;

while ((done !== 1'b1) &&
               (timeout_count< 20000)) begin

            @(negedge clk);

            timeout_count = timeout_count + 1;

        end

if (done !== 1'b1) begin
            $fatal(1, "TEST 3 FAILED: Transaction timeout");
        end

        $display("TEST 3 PASSED");

// -------------------------------------
        // TEST 4: TRANSACTION STATUS
        // -------------------------------------

        $display("\nTEST 4: Transaction status");

if (busy == 0 && CS_n == 1) begin
            $display("TEST 4 PASSED");
        end
        else begin
            $fatal(1, "TEST 4 FAILED");
        end

// -------------------------------------
        // TEST 5: RX FIFO STORAGE
        // -------------------------------------

        $display("\nTEST 5: RX FIFO storage");

if (!rx_empty) begin
            $display("TEST 5 PASSED");
        end
        else begin
            $fatal(1, "TEST 5 FAILED: RX FIFO empty");
        end

// -------------------------------------
        // TEST 6: FIRST RECEIVED BYTE
        // -------------------------------------

        $display("\nTEST 6: First RX FIFO read");

        read_rx_fifo(received_data_1);

$display("Received byte 1 = %h",
                 received_data_1);

if (received_data_1 == 8'hA5) begin
            $display("TEST 6 PASSED");
        end
        else begin
            $fatal(1, "TEST 6 FAILED: Expected A5");
        end

// -------------------------------------
        // TEST 7: SECOND RECEIVED BYTE
        // -------------------------------------

        $display("\nTEST 7: Second RX FIFO read");

        read_rx_fifo(received_data_2);

$display("Received byte 2 = %h",
                 received_data_2);

if (received_data_2 == 8'h3C) begin
            $display("TEST 7 PASSED");
        end
        else begin
            $fatal(1, "TEST 7 FAILED: Expected 3C");
        end

// -------------------------------------
        // TEST 8: RX FIFO EMPTY CHECK
        // -------------------------------------

        $display("\nTEST 8: RX FIFO empty check");

if (rx_empty) begin
            $display("TEST 8 PASSED");
        end
        else begin
            $fatal(1, "TEST 8 FAILED");
        end

// -------------------------------------
        // ERROR FLAG CHECK
        // -------------------------------------

        $display("\nChecking error indicators");

if (tx_underrun ||
            rx_overflow ||
            tx_overflow ||
            tx_underflow ||
            rx_underflow) begin

            $fatal(1, "Unexpected FIFO/controller error");

        end

        else begin

            $display("No unexpected errors detected");

        end

// -------------------------------------
        // FINAL RESULT
        // -------------------------------------

$display("");
        $display("======================================");
        $display(" ALL 8 TESTS COMPLETED SUCCESSFULLY");
        $display("======================================");

        $finish;

    end

endmodule