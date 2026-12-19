`timescale 1ns/1ps
`default_nettype none

module instruction_memory(
    input logic clk_i,

    // single port memory interface
    input logic enable_i,
    input logic write_en_i,
    input logic [8:0] addr_i,
    input logic [31:0] write_data_i,
    output logic [31:0] read_data_o
);

    // memory depth
    localparam integer IMEM_DEPTH = 512;

    // the array is deliberately not reset. replace only this wrapper for a
    // foundry macro. a read requested at edge n is captured by ir at n+1.
    logic [31:0] ram [0:IMEM_DEPTH - 1];

    always_ff @(posedge clk_i) begin
        if (enable_i) begin
            if (write_en_i) ram[addr_i] <= write_data_i;
            else read_data_o <= ram[addr_i];
        end
    end

endmodule

`default_nettype wire
