`timescale 1ns/1ps
`default_nettype none

module delay_counter(
    input logic clk_i,
    input logic rstn_i,

    // delay control
    input logic clear_i,
    input logic load_i,
    input logic execute_i,
    input logic [11:0] delay_i,

    // delay status
    output logic ready_o
);

    logic [11:0] remaining;

    assign ready_o = remaining == 0;

    // count only the extra execute cycles after the instruction fetch
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) remaining <= 0;
        else if (clear_i) remaining <= 0;
        else if (load_i) remaining <= delay_i;
        else if (execute_i && !ready_o) remaining <= remaining - 1'b1;
    end

endmodule

`default_nettype wire
