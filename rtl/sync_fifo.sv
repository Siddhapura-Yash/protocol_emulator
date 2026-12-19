`timescale 1ns/1ps
`default_nettype none

module sync_fifo #(
    parameter integer WIDTH = 8,
    parameter integer DEPTH = 16,
    localparam integer AW = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    localparam integer CW = $clog2(DEPTH + 1)
)(
    input logic clk_i,
    input logic rstn_i,

    // fifo control
    input logic clear_i,
    input logic push_i,
    input logic pop_i,

    // data interface
    input logic [WIDTH-1:0] data_i,
    output logic [WIDTH-1:0] data_o,

    // fifo status
    output logic full_o,
    output logic empty_o,
    output logic [CW-1:0] count_o
);

    logic [WIDTH - 1:0] mem [0:DEPTH - 1];
    logic [AW - 1:0] wr, rd;

    // expose the current head without waiting for a pop
    assign full_o  = count_o == CW'(DEPTH);
    assign empty_o = count_o == 0;
    assign data_o  = empty_o ? '0 : mem[rd];

    wire push = push_i && !full_o;
    wire pop  = pop_i && !empty_o;

    // write only accepted entries and leave the memory unreset
    always_ff @(posedge clk_i) begin
        if (!clear_i && push) mem[wr] <= data_i;
    end

    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            wr      <= 0;
            rd      <= 0;
            count_o <= 0;
        end else if (clear_i) begin
            wr      <= 0;
            rd      <= 0;
            count_o <= 0;
        end else begin
            if (push) wr <= (wr == AW'(DEPTH - 1)) ? '0 : wr + 1'b1;
            if (pop)  rd <= (rd == AW'(DEPTH - 1)) ? '0 : rd + 1'b1;

            // simultaneous push and pop leave the count unchanged
            case ({push, pop})
                2'b10: count_o <= count_o + 1'b1;
                2'b01: count_o <= count_o - 1'b1;
                default: count_o <= count_o;
            endcase
        end
    end

endmodule

`default_nettype wire
