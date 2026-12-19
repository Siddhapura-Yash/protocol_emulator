`timescale 1ns/1ps
`default_nettype none

module register_bank(
    input logic clk_i,
    input logic rstn_i,

    // instruction control
    input logic start_i,
    input logic commit_i,
    input logic [4:0] opcode_i,
    input logic [9:0] operand_i,

    // loop counters
    output logic [7:0] x_o,
    output logic [7:0] y_o
);

    // instruction opcodes
    localparam logic [4:0] OP_LDI  = 5'd8;
    localparam logic [4:0] OP_DJNZ = 5'd9;

    // register selection
    localparam logic [1:0] REG_X = 2'd0;
    localparam logic [1:0] REG_Y = 2'd1;

    // load or decrement the selected loop counter
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            x_o <= 0;
            y_o <= 0;
        end else if (start_i) begin
            x_o <= 0;
            y_o <= 0;
        end else if (commit_i) begin
            if (opcode_i == OP_LDI) begin
                if (operand_i[9:8] == REG_X) x_o <= operand_i[7:0];
                if (operand_i[9:8] == REG_Y) y_o <= operand_i[7:0];
            end else if (opcode_i == OP_DJNZ) begin
                if (operand_i[9]) y_o <= y_o - 1'b1;
                else x_o <= x_o - 1'b1;
            end
        end
    end

endmodule

`default_nettype wire
