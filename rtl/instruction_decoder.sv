`timescale 1ns/1ps
`default_nettype none

module instruction_decoder(
    // instruction and side pin
    input logic [31:0] instruction_i,
    input logic [2:0] side_pin_i,

    // decoded fields
    output logic [4:0] opcode_o,
    output logic [11:0] delay_o,
    output logic [1:0] side_o,
    output logic [12:0] operand_o,
    output logic [3:0] error_o
);

    // instruction opcodes
    localparam logic [4:0] OP_NOP  = 5'd0;
    localparam logic [4:0] OP_PIN  = 5'd1;
    localparam logic [4:0] OP_DIR  = 5'd2;
    localparam logic [4:0] OP_OUT  = 5'd3;
    localparam logic [4:0] OP_IN   = 5'd4;
    localparam logic [4:0] OP_TEST = 5'd5;
    localparam logic [4:0] OP_WAIT = 5'd6;
    localparam logic [4:0] OP_BR   = 5'd7;
    localparam logic [4:0] OP_LDI  = 5'd8;
    localparam logic [4:0] OP_DJNZ = 5'd9;
    localparam logic [4:0] OP_PULL = 5'd10;
    localparam logic [4:0] OP_PUSH = 5'd11;
    localparam logic [4:0] OP_HALT = 5'd20;

    // fault codes
    localparam logic [3:0] F_NONE      = 4'd0;
    localparam logic [3:0] F_OPCODE    = 4'd1;
    localparam logic [3:0] F_OPERAND   = 4'd2;
    localparam logic [3:0] F_COLLISION = 4'd4;

    // side operations
    localparam logic [1:0] KEEP = 2'd0;

    // split the instruction into its four fields
    assign {opcode_o, delay_o, side_o, operand_o} = instruction_i;

    // check unused bits and reject conflicting pin updates
    always @* begin
        error_o = F_NONE;
        case (opcode_o)
            OP_NOP, OP_PULL, OP_PUSH:
                if (|operand_o) error_o = F_OPERAND;
            OP_HALT:
                if (|operand_o || side_o != KEEP) error_o = F_OPERAND;
            OP_PIN, OP_DIR, OP_OUT:
                if (|operand_o[12:4]) error_o = F_OPERAND;
                else if (side_o != KEEP && side_pin_i == operand_o[2:0])
                    error_o = F_COLLISION;
            OP_IN, OP_WAIT:
                if (|operand_o[12:5] || operand_o[3]) error_o = F_OPERAND;
            OP_TEST:
                if (|operand_o[12:3]) error_o = F_OPERAND;
            OP_BR: error_o = F_NONE;
            OP_LDI, OP_DJNZ:
                if (|operand_o[12:10]) error_o = F_OPERAND;
            default: error_o = F_OPCODE;
        endcase
    end

endmodule

`default_nettype wire
