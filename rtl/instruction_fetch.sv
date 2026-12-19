`timescale 1ns/1ps
`default_nettype none

module instruction_fetch(
    input logic clk_i,
    input logic rstn_i,

    // fetch control
    input logic disarm_i,
    input logic start_i,
    input logic advance_i,
    input logic capture_i,

    // instruction address
    input logic [8:0] entry_i,
    input logic [8:0] next_pc_i,

    // host memory access
    input logic host_en_i,
    input logic host_we_i,
    input logic [8:0] host_addr_i,
    input logic [31:0] host_data_i,

    // memory and instruction outputs
    output logic [31:0] read_data_o,
    output logic [31:0] instruction_o,
    output logic [8:0] pc_o,
    output logic valid_o
);

    // use the resolved next address on the commit edge
    wire request = start_i || advance_i;
    wire [8:0] fetch_addr = start_i ? entry_i : next_pc_i;

    instruction_memory mem (
        .clk_i(clk_i),
        .enable_i(request || host_en_i),
        .write_en_i(host_en_i && host_we_i && !request),
        .addr_i(request ? fetch_addr : host_addr_i),
        .write_data_i(host_data_i),
        .read_data_o(read_data_o)
    );

    // hold the instruction until the next fetch or disarm
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            pc_o          <= 0;
            valid_o       <= 0;
            instruction_o <= 0;
        end else if (disarm_i) valid_o <= 0;
        else if (request) begin
            pc_o    <= fetch_addr;
            valid_o <= 0;
        end else if (capture_i) begin
            instruction_o <= read_data_o;
            valid_o       <= 1;
        end
    end

endmodule

`default_nettype wire
