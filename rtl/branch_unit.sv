`timescale 1ns/1ps
`default_nettype none

module branch_unit(
    // instruction inputs
    input logic [8:0] pc_i,
    input logic [4:0] opcode_i,
    input logic [12:0] operand_i,

    // register values
    input logic [7:0] x_i,
    input logic [7:0] y_i,
    input logic [7:0] osr_i,
    input logic [7:0] isr_i,

    // branch flags
    input logic test_i,
    input logic last_i,
    input logic tx_empty_i,
    input logic rx_full_i,

    // next instruction address
    output logic [9:0] next_pc_o
);

    // instruction opcodes
    localparam logic [4:0] OP_BR   = 5'd7;
    localparam logic [4:0] OP_DJNZ = 5'd9;

    // branch conditions
    localparam logic [3:0] AL      = 4'd0;
    localparam logic [3:0] T       = 4'd1;
    localparam logic [3:0] NT      = 4'd2;
    localparam logic [3:0] XZ      = 4'd3;
    localparam logic [3:0] XNZ     = 4'd4;
    localparam logic [3:0] YZ      = 4'd5;
    localparam logic [3:0] YNZ     = 4'd6;
    localparam logic [3:0] TXNE    = 4'd7;
    localparam logic [3:0] RXSPACE = 4'd8;
    localparam logic [3:0] TXEMPTY = 4'd9;
    localparam logic [3:0] RXFULL  = 4'd10;
    localparam logic [3:0] ISRZ    = 4'd11;
    localparam logic [3:0] OSRZ    = 4'd12;
    localparam logic [3:0] LAST    = 4'd13;
    localparam logic [3:0] NLAST   = 4'd14;
    localparam logic [3:0] NEVER   = 4'd15;

    logic take;

    always @* begin
        case (operand_i[12:9])
            AL:      take = 1;
            T:       take = test_i;
            NT:      take = !test_i;
            XZ:      take = x_i == 0;
            XNZ:     take = x_i != 0;
            YZ:      take = y_i == 0;
            YNZ:     take = y_i != 0;
            TXNE:    take = !tx_empty_i;
            RXSPACE: take = !rx_full_i;
            TXEMPTY: take = tx_empty_i;
            RXFULL:  take = rx_full_i;
            ISRZ:    take = isr_i == 0;
            OSRZ:    take = osr_i == 0;
            LAST:    take = last_i;
            NLAST:   take = !last_i;
            NEVER:   take = 0;
            default: take = 0;
        endcase

        // a count of one falls through after the decrement
        if (opcode_i == OP_DJNZ) take = (operand_i[9] ? y_i : x_i) != 8'd1;

        if ((opcode_i == OP_BR || opcode_i == OP_DJNZ) && take)
            next_pc_o = {1'b0, operand_i[8:0]};
        else next_pc_o = {1'b0, pc_i} + 10'd1;
    end

endmodule

`default_nettype wire
