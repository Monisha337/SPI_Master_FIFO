
`timescale 1ns / 1ps

module spi_clock_gen #(
    parameter DIV_WIDTH = 16
)(
    input wire clk,
    input wire rst_n,

    input wire enable,

    input wire [DIV_WIDTH-1:0] clk_div,

    input wire cpol,
    input wire cpha,

    output reg sclk,

    output reg sample_tick,
    output reg shift_tick
);

    // Clock divider counter
    reg [DIV_WIDTH-1:0] div_count;

    // Clock generation and edge control
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            div_count   <= 0;
            sclk        <= 0;
            sample_tick <= 0;
            shift_tick  <= 0;
        end

        else begin

            // Default: control pulses remain low
            sample_tick <= 0;
            shift_tick  <= 0;

            if (!enable) begin

                // Return SPI clock to its idle polarity
                div_count <= 0;
                sclk      <= cpol;

            end

            else begin

                // Generate one SCLK transition every clk_div cycles.
                // A divider value of zero is treated as one.

                if (div_count == ((clk_div == 0) ?
                                  {DIV_WIDTH{1'b0}} :
                                  clk_div - 1'b1)) begin

                    div_count <= 0;

                    // Toggle SPI clock
                    sclk <= ~sclk;

                    // Leading edge: transition away from CPOL
                    if (sclk == cpol) begin

                        if (cpha == 0)
                            sample_tick <= 1;
                        else
                            shift_tick <= 1;

                    end

                    // Trailing edge: transition back to CPOL
                    else begin

                        if (cpha == 0)
                            shift_tick <= 1;
                        else
                            sample_tick <= 1;

                    end

                end

                else begin
                    div_count <= div_count + 1'b1;
                end

            end

        end

    end

endmodule
