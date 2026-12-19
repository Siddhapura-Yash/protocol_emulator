`timescale 1ns/1ps
`default_nettype none

module timeout_counter(
    input logic clk_i,
    input logic rstn_i,

    // stall timeout
    input logic stalled_i,
    input logic [23:0] limit_i,
    output logic expired_o
);

    logic [23:0] age;

    // a zero limit disables the timeout
    assign expired_o = stalled_i && limit_i != 0 && age == limit_i - 1'b1;

    // count consecutive blocked cycles only
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) age <= 0;
        else if (!stalled_i || limit_i == 0) age <= 0;
        else if (!expired_o) age <= age + 1'b1;
    end

endmodule

`default_nettype wire
