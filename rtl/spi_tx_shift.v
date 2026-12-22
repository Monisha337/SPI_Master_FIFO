
`timescale 1ns / 1ps

module spi_tx_shift #(
    parameter DATA_WIDTH = 8
)(
    input wire clk,
    input wire rst_n,

    // Parallel data interface
    input wire load,
    input wire [DATA_WIDTH-1:0] parallel_data,

    // SPI timing control
    input wire shift_tick,
    input wire cpha,

    // Serial output
    output reg mosi,

    // Status signals
    output reg busy,
    output reg done
);

    // Internal shift register
    reg [DATA_WIDTH-1:0] shift_reg;

    // Number of shift operations completed
    reg [31:0] bit_count;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            shift_reg <= 0;
            bit_count <= 0;

            mosi <= 0;
            busy <= 0;
            done <= 0;

        end

        else begin

            // Default: done is a one-cycle pulse
            done <= 0;

            // Load new parallel data when transmitter is idle
            if (load && !busy) begin

                shift_reg <= parallel_data;
                bit_count <= 0;

                busy <= 1;

                // CPHA 0: First bit is available immediately.
                // CPHA 1: First bit is launched on shift_tick.
                if (cpha == 0)
                    mosi <= parallel_data[DATA_WIDTH-1];
                else
                    mosi <= 0;

            end

            // Shift data when shift_tick is asserted
            else if (shift_tick && busy) begin

                // CPHA 1: Output current MSB on the leading edge.
                if (cpha == 1)
                    mosi <= shift_reg[DATA_WIDTH-1];

                // CPHA 0: Advance to the next bit after sampling.
                else
                    mosi <= shift_reg[DATA_WIDTH-2];

                // Shift register left by one position
                shift_reg <= {shift_reg[DATA_WIDTH-2:0], 1'b0};

                // Check whether all bits have been transmitted
                if (bit_count == DATA_WIDTH-1) begin

                    bit_count <= 0;
                    busy <= 0;
                    done <= 1;

                end

                else begin

                    bit_count <= bit_count + 1'b1;

                end

            end

        end

    end

endmodule
