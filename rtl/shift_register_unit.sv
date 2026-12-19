`timescale 1ns/1ps
`default_nettype none

module shift_register_unit(
    input logic clk_i,
    input logic rstn_i,

    // execution control
    input logic start_i,
    input logic commit_i,
    input logic sample_i,

    // decoded instruction
    input logic [4:0] opcode_i,
    input logic [9:0] operand_i,

    // transmit fifo
    input logic [7:0] tx_head_i,

    // shift registers and flags
    output logic [7:0] osr_o,
    output logic [7:0] isr_o,
    output logic serial_o,
    output logic last_o,
    output logic test_o
);

    // instruction opcodes
    localparam logic [4:0] OP_OUT  = 5'd3;
    localparam logic [4:0] OP_IN   = 5'd4;
    localparam logic [4:0] OP_TEST = 5'd5;
    localparam logic [4:0] OP_LDI  = 5'd8;
    localparam logic [4:0] OP_PULL = 5'd10;

    // register selection
    localparam logic [1:0] REG_OSR = 2'd2;
    localparam logic [1:0] REG_ISR = 2'd3;

    // select the outgoing bit before shifting
    assign serial_o = operand_i[3] ? osr_o[7] : osr_o[0];

    // shift once per committed instruction
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            osr_o  <= 0;
            isr_o  <= 0;
            last_o <= 0;
            test_o <= 0;
        end else if (start_i) begin
            osr_o  <= 0;
            isr_o  <= 0;
            last_o <= 0;
            test_o <= 0;
        end else if (commit_i) begin
            case (opcode_i)
                OP_LDI: begin
                    if (operand_i[9:8] == REG_OSR) osr_o <= operand_i[7:0];
                    if (operand_i[9:8] == REG_ISR) isr_o <= operand_i[7:0];
                end
                OP_TEST: test_o <= sample_i;
                OP_PULL: osr_o <= tx_head_i;
                OP_OUT: begin
                    last_o <= serial_o;
                    osr_o  <= operand_i[3] ? {osr_o[6:0], 1'b0} : {1'b0, osr_o[7:1]};
                end
                OP_IN: isr_o <= operand_i[4] ? {isr_o[6:0], sample_i} :
                                                   {sample_i, isr_o[7:1]};
                default: ;
            endcase
        end
    end

endmodule

`default_nettype wire
