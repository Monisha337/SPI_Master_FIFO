
`timescale 1ns / 1ps

module spi_master_top #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_ADDR_WIDTH = 4,
    parameter COUNT_WIDTH = 16,
    parameter DIV_WIDTH = 16
)(
    input wire clk,
    input wire rst_n,

    // Transaction control
    input wire start,
    input wire [COUNT_WIDTH-1:0] transfer_len,

    // SPI configuration
    input wire [DIV_WIDTH-1:0] clk_div,
    input wire cpol,
    input wire cpha,

    // TX FIFO interface
    input wire tx_wr_en,
    input wire [DATA_WIDTH-1:0] tx_data_in,
    output wire tx_full,
    output wire tx_empty,

    // RX FIFO interface
    input wire rx_rd_en,
    output wire [DATA_WIDTH-1:0] rx_data_out,
    output wire rx_full,
    output wire rx_empty,

    // SPI physical interface
    input wire MISO,
    output wire MOSI,
    output wire SCLK,
    output wire CS_n,

    // Transaction status
    output wire busy,
    output wire done,

    // Error indicators
    output wire tx_underrun,
    output wire rx_overflow,
    output wire tx_overflow,
    output wire tx_underflow,
    output wire rx_underflow
);

    // =========================================
    // INTERNAL SIGNAL DECLARATIONS
    // =========================================

    // TX FIFO data
    wire [DATA_WIDTH-1:0] tx_fifo_data;
    wire tx_fifo_rd_en;
    wire [FIFO_ADDR_WIDTH:0] tx_occupancy;

    // RX data path
    wire [DATA_WIDTH-1:0] rx_shift_data;
    wire [DATA_WIDTH-1:0] rx_fifo_data;

    // RX FIFO control
    wire rx_fifo_wr_en;
    wire rx_fifo_overflow;
    wire [FIFO_ADDR_WIDTH:0] rx_occupancy;

    // Controller signals
    wire tx_load;
    wire tx_done;
    wire rx_start;
    wire rx_data_valid;
    wire clk_enable;

    // SPI timing signals
    wire sample_tick;
    wire shift_tick;


    // =========================================
    // TX FIFO
    // =========================================

    tx_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(FIFO_ADDR_WIDTH)
    ) TX_FIFO (

        .clk(clk),
        .rst_n(rst_n),

        .wr_en(tx_wr_en),
        .rd_en(tx_fifo_rd_en),

        .data_in(tx_data_in),
        .data_out(tx_fifo_data),

        .full(tx_full),
        .empty(tx_empty),

        .overflow(tx_overflow),
        .underflow(tx_underflow),

        .occupancy(tx_occupancy)
    );


    // =========================================
    // RX FIFO
    // =========================================

    rx_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(FIFO_ADDR_WIDTH)
    ) RX_FIFO (

        .clk(clk),
        .rst_n(rst_n),

        .wr_en(rx_fifo_wr_en),
        .rd_en(rx_rd_en),

        .data_in(rx_fifo_data),
        .data_out(rx_data_out),

        .full(rx_full),
        .empty(rx_empty),

        .overflow(rx_fifo_overflow),
        .underflow(rx_underflow),

        .occupancy(rx_occupancy)
    );


    // =========================================
    // SPI CLOCK GENERATOR
    // =========================================

    spi_clock_gen #(
        .DIV_WIDTH(DIV_WIDTH)
    ) SPI_CLOCK_GEN (

        .clk(clk),
        .rst_n(rst_n),

        .enable(clk_enable),

        .clk_div(clk_div),

        .cpol(cpol),
        .cpha(cpha),

        .sclk(SCLK),

        .sample_tick(sample_tick),
        .shift_tick(shift_tick)
    );


    // =========================================
    // SPI TRANSMIT SHIFT REGISTER
    // =========================================

    spi_tx_shift #(
        .DATA_WIDTH(DATA_WIDTH)
    ) TX_SHIFT_REG (

        .clk(clk),
        .rst_n(rst_n),

        .load(tx_load),
        .parallel_data(tx_fifo_data),

        .shift_tick(shift_tick),
        .cpha(cpha),

        .mosi(MOSI),

        .busy(),
        .done(tx_done)
    );


    // =========================================
    // SPI RECEIVE SHIFT REGISTER
    // =========================================

    spi_rx_shift #(
        .DATA_WIDTH(DATA_WIDTH)
    ) RX_SHIFT_REG (

        .clk(clk),
        .rst_n(rst_n),

        .start(rx_start),

        .miso(MISO),

        .sample_tick(sample_tick),

        .data_out(rx_shift_data),

        .data_valid(rx_data_valid),
        .busy()
    );


    // =========================================
    // SPI MASTER CONTROLLER
    // =========================================

    spi_controller #(
        .DATA_WIDTH(DATA_WIDTH),
        .COUNT_WIDTH(COUNT_WIDTH)
    ) SPI_CONTROLLER (

        .clk(clk),
        .rst_n(rst_n),

        // Transaction control
        .start(start),
        .transfer_len(transfer_len),

        // TX FIFO interface
        .tx_fifo_empty(tx_empty),
        .tx_fifo_rd_en(tx_fifo_rd_en),

        // RX FIFO interface
        .rx_fifo_full(rx_full),
        .rx_fifo_wr_en(rx_fifo_wr_en),
        .rx_fifo_data(rx_fifo_data),

        // TX shift register interface
        .tx_load(tx_load),
        .tx_done(tx_done),

        // RX shift register interface
        .rx_start(rx_start),
        .rx_data(rx_shift_data),
        .rx_data_valid(rx_data_valid),

        // SPI clock control
        .clk_enable(clk_enable),

        // SPI interface
        .cs_n(CS_n),

        // Transaction status
        .busy(busy),
        .done(done),

        // Error indicators
        .tx_underrun(tx_underrun),
        .rx_overflow(rx_overflow)
    );

endmodule
