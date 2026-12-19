`timescale 1ns/1ps
`default_nettype none

module protocol_datapath(
    input logic clk_i,
    input logic rstn_i,

    // execution control
    input logic start_i,
    input logic commit_i,
    input logic release_i,

    // decoded instruction
    input logic [4:0] opcode_i,
    input logic [9:0] operand_i,
    input logic [1:0] side_i,

    // pin configuration
    input logic [2:0] side_pin_i,
    input logic [7:0] init_out_i,
    input logic [7:0] init_dir_i,
    input logic [7:0] od_i,
    input logic [7:0] gpio_i,

    // fifo interface
    input logic tx_push_i,
    input logic rx_pop_i,
    input logic tx_clear_i,
    input logic rx_clear_i,
    input logic [7:0] tx_data_i,
    output logic [7:0] rx_data_o,

    // gpio interface
    output logic [7:0] gpio_o,
    output logic [7:0] gpio_oe_o,
    output logic [7:0] sync_o,

    // fifo status
    output logic [4:0] tx_count_o,
    output logic [4:0] rx_count_o,
    output logic tx_empty_o,
    output logic tx_full_o,
    output logic rx_empty_o,
    output logic rx_full_o,

    // registers and flags
    output logic [7:0] x_o,
    output logic [7:0] y_o,
    output logic [7:0] osr_o,
    output logic [7:0] isr_o,
    output logic last_o,
    output logic test_o
);

    // memory depth
    localparam integer FIFO_DEPTH = 16;

    // instruction opcodes
    localparam logic [4:0] OP_PULL = 5'd10;
    localparam logic [4:0] OP_PUSH = 5'd11;

    logic [7:0] tx_head;
    logic serial_bit;

    // pop the transmit fifo only when pull commits
    sync_fifo #(
        .DEPTH(FIFO_DEPTH)
    ) tx_fifo (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .clear_i(tx_clear_i),
        .push_i(tx_push_i),
        .pop_i(commit_i && opcode_i == OP_PULL),
        .data_i(tx_data_i),
        .data_o(tx_head),
        .count_o(tx_count_o),
        .empty_o(tx_empty_o),
        .full_o(tx_full_o)
    );

    // push the receive register only when the fifo has space
    sync_fifo #(
        .DEPTH(FIFO_DEPTH)
    ) rx_fifo (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .clear_i(rx_clear_i),
        .push_i(commit_i && opcode_i == OP_PUSH),
        .pop_i(rx_pop_i),
        .data_i(isr_o),
        .data_o(rx_data_o),
        .count_o(rx_count_o),
        .empty_o(rx_empty_o),
        .full_o(rx_full_o)
    );

    // loop counters and serial data path
    register_bank regs (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .commit_i(commit_i),
        .opcode_i(opcode_i),
        .operand_i(operand_i[9:0]),
        .x_o(x_o),
        .y_o(y_o)
    );

    shift_register_unit shifts (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .commit_i(commit_i),
        .opcode_i(opcode_i),
        .operand_i(operand_i[9:0]),
        .sample_i(sync_o[operand_i[2:0]]),
        .tx_head_i(tx_head),
        .serial_o(serial_bit),
        .osr_o(osr_o),
        .isr_o(isr_o),
        .last_o(last_o),
        .test_o(test_o)
    );

    // drive the pins and sample the external inputs
    gpio_controller pins (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .commit_i(commit_i),
        .release_i(release_i),
        .serial_i(serial_bit),
        .init_out_i(init_out_i),
        .init_dir_i(init_dir_i),
        .od_i(od_i),
        .gpio_i(gpio_i),
        .side_pin_i(side_pin_i),
        .opcode_i(opcode_i),
        .operand_i(operand_i[3:0]),
        .side_i(side_i),
        .sync_o(sync_o),
        .gpio_o(gpio_o),
        .gpio_oe_o(gpio_oe_o)
    );

endmodule

`default_nettype wire
