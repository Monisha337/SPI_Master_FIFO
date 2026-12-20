
`timescale 1ns / 1ps

module tx_fifo #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
)(
    input wire clk,
    input wire rst_n,

    input wire wr_en,
    input wire rd_en,
    input wire [DATA_WIDTH-1:0] data_in,

    output reg [DATA_WIDTH-1:0] data_out,

    output wire full,
    output wire empty,

    output reg overflow,
    output reg underflow,

    output wire [ADDR_WIDTH:0] occupancy
);

    // Calculate FIFO depth
    localparam DEPTH = (1 << ADDR_WIDTH);

    // FIFO memory array
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Extended read and write pointers
    reg [ADDR_WIDTH:0] wr_ptr;
    reg [ADDR_WIDTH:0] rd_ptr;

    // FIFO occupancy counter
    reg [ADDR_WIDTH:0] count;

    // Read and write acceptance signals
    wire rd_accept;
    wire wr_accept;

    // FIFO status flags
    assign empty = (wr_ptr == rd_ptr);

    assign full =
        (wr_ptr[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH]) &&
        (wr_ptr[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]);

    assign occupancy = count;

    // Read and write control
    assign rd_accept = rd_en && !empty;

    assign wr_accept = wr_en && (!full || rd_accept);

    // FIFO sequential logic
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            wr_ptr    <= 0;
            rd_ptr    <= 0;
            count     <= 0;
            data_out  <= 0;

            overflow  <= 0;
            underflow <= 0;

        end

        else begin

            // Error detection
            overflow  <= wr_en && full && !rd_accept;
            underflow <= rd_en && empty;

            // Write operation
            if (wr_accept) begin

                mem[wr_ptr[ADDR_WIDTH-1:0]] <= data_in;

                wr_ptr <= wr_ptr + 1'b1;

            end

            // Synchronous read operation
            if (rd_accept) begin

                data_out <= mem[rd_ptr[ADDR_WIDTH-1:0]];

                rd_ptr <= rd_ptr + 1'b1;

            end

            // Occupancy counter update
            case ({wr_accept, rd_accept})

                2'b10: count <= count + 1'b1;

                2'b01: count <= count - 1'b1;

                2'b11: count <= count;

                default: count <= count;

            endcase

        end

    end

endmodule
