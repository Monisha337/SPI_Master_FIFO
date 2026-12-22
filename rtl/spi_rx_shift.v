
`timescale 1ns / 1ps

module spi_rx_shift #(
    parameter DATA_WIDTH = 8
)(
    input wire clk,
    input wire rst_n,

    // Reception control
    input wire start,

    // SPI serial input
    input wire miso,

    // SPI timing control
    input wire sample_tick,

    // Parallel data output
    output reg [DATA_WIDTH-1:0] data_out,

    // Status signals
    output reg data_valid,
    output reg busy
);

    // Internal receive shift register
    reg [DATA_WIDTH-1:0] shift_reg;

    // Number of received bits
    reg [31:0] bit_count;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            shift_reg  <= 0;
            bit_count  <= 0;

            data_out   <= 0;
            data_valid <= 0;
            busy       <= 0;

        end

        else begin

            // Default: data_valid is a one-cycle pulse
            data_valid <= 0;

            // Start a new reception
            if (start && !busy) begin

                shift_reg <= 0;
                bit_count <= 0;
                busy      <= 1;

            end

            // Sample serial input on sample_tick
            else if (sample_tick && busy) begin

                // Shift left and append incoming MISO bit
                shift_reg <= {
                    shift_reg[DATA_WIDTH-2:0],
                    miso
                };

                // Check whether this is the final bit
                if (bit_count == DATA_WIDTH-1) begin

                    data_out <= {
                        shift_reg[DATA_WIDTH-2:0],
                        miso
                    };

                    bit_count  <= 0;
                    busy       <= 0;
                    data_valid <= 1;

                end

                else begin

                    bit_count <= bit_count + 1'b1;

                end

            end

        end

    end

endmodule
