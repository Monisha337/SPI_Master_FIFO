
`timescale 1ns / 1ps

module spi_controller #(
    parameter DATA_WIDTH = 8,
    parameter COUNT_WIDTH = 16
)(
    input wire clk,
    input wire rst_n,

    // Transaction control
    input wire start,
    input wire [COUNT_WIDTH-1:0] transfer_len,

    // TX FIFO interface
    input wire tx_fifo_empty,
    output reg tx_fifo_rd_en,

    // RX FIFO interface
    input wire rx_fifo_full,
    output reg rx_fifo_wr_en,
    output wire [DATA_WIDTH-1:0] rx_fifo_data,

    // TX shift register interface
    output reg tx_load,
    input wire tx_done,

    // RX shift register interface
    output reg rx_start,
    input wire [DATA_WIDTH-1:0] rx_data,
    input wire rx_data_valid,

    // SPI clock generator control
    output reg clk_enable,

    // SPI interface control
    output reg cs_n,

    // Status
    output reg busy,
    output reg done,

    // Error indicators
    output reg tx_underrun,
    output reg rx_overflow
);

    // FSM state encoding
    localparam IDLE     = 3'b000;
    localparam READ_TX  = 3'b001;
    localparam LOAD_TX  = 3'b010;
    localparam TRANSFER = 3'b011;
    localparam STORE_RX = 3'b100;
    localparam FINISH   = 3'b101;

    reg [2:0] state;

    // Remaining bytes in transaction
    reg [COUNT_WIDTH-1:0] bytes_remaining;

    // Completion tracking
    reg tx_done_seen;
    reg rx_valid_seen;

    // Pass received data to RX FIFO
    assign rx_fifo_data = rx_data;


    // FSM sequential logic
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            state          <= IDLE;
            bytes_remaining <= 0;

            tx_done_seen  <= 0;
            rx_valid_seen <= 0;

            done         <= 0;
            busy         <= 0;

            tx_underrun  <= 0;
            rx_overflow  <= 0;

        end

        else begin

            // Default pulse values
            done        <= 0;
            tx_underrun <= 0;
            rx_overflow <= 0;

            case (state)

                // --------------------------------
                // IDLE
                // --------------------------------
                IDLE: begin

                    busy <= 0;

                    tx_done_seen  <= 0;
                    rx_valid_seen <= 0;

                    if (start && transfer_len != 0) begin

                        bytes_remaining <= transfer_len;
                        busy <= 1;

                        if (tx_fifo_empty) begin

                            tx_underrun <= 1;
                            state <= FINISH;

                        end

                        else begin

                            state <= READ_TX;

                        end

                    end

                end


                // --------------------------------
                // READ TX FIFO
                // --------------------------------
                READ_TX: begin

                    if (tx_fifo_empty) begin

                        tx_underrun <= 1;
                        state <= FINISH;

                    end

                    else begin

                        state <= LOAD_TX;

                    end

                end


                // --------------------------------
                // LOAD SHIFT REGISTERS
                // --------------------------------
                LOAD_TX: begin

                    tx_done_seen  <= 0;
                    rx_valid_seen <= 0;

                    state <= TRANSFER;

                end


                // --------------------------------
                // SPI DATA TRANSFER
                // --------------------------------
                TRANSFER: begin

                    if (tx_done)
                        tx_done_seen <= 1;

                    if (rx_data_valid)
                        rx_valid_seen <= 1;

                    // Wait for both TX and RX completion
                    if ((tx_done || tx_done_seen) &&
                        (rx_data_valid || rx_valid_seen)) begin

                        state <= STORE_RX;

                    end

                end


                // --------------------------------
                // STORE RECEIVED BYTE
                // --------------------------------
                STORE_RX: begin

                    if (rx_fifo_full) begin

                        rx_overflow <= 1;
                        state <= FINISH;

                    end

                    else begin

                        if (bytes_remaining == 1) begin

                            bytes_remaining <= 0;
                            state <= FINISH;

                        end

                        else begin

                            bytes_remaining <= bytes_remaining - 1'b1;
                            state <= READ_TX;

                        end

                    end

                end


                // --------------------------------
                // FINISH
                // --------------------------------
                FINISH: begin

                    done  <= 1;
                    busy  <= 0;
                    state <= IDLE;

                end


                default: begin

                    state <= IDLE;
                    busy  <= 0;

                end

            endcase

        end

    end


    // FSM output logic
    always @(*) begin

        // Default outputs
        tx_fifo_rd_en = 0;
        tx_load       = 0;
        rx_start      = 0;

        rx_fifo_wr_en = 0;

        clk_enable    = 0;

        cs_n          = 1;

        case (state)

            READ_TX: begin

                tx_fifo_rd_en = !tx_fifo_empty;
                cs_n = 0;

            end


            LOAD_TX: begin

                tx_load  = 1;
                rx_start = 1;

                cs_n = 0;

            end


            TRANSFER: begin

                clk_enable = 1;

                cs_n = 0;

            end


            STORE_RX: begin

                rx_fifo_wr_en = !rx_fifo_full;

                cs_n = 0;

            end


            default: begin

                cs_n = 1;

            end

        endcase

    end

endmodule
