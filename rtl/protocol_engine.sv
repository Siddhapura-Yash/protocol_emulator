`timescale 1ns/1ps
`default_nettype none

module protocol_engine(
    input logic clk_i,
    input logic rstn_i,

    // command interface
    input logic start_i,
    input logic disarm_i,
    input logic clear_status_i,

    // instruction memory
    input logic [8:0] entry_i,
    input logic [8:0] imem_addr_i,
    input logic [9:0] length_i,
    input logic imem_en_i,
    input logic imem_we_i,
    input logic [31:0] imem_data_i,
    output logic [31:0] imem_data_o,

    // engine configuration
    input logic [23:0] limit_i,
    input logic [7:0] init_out_i,
    input logic [7:0] init_dir_i,
    input logic [7:0] od_i,
    input logic [7:0] gpio_i,
    input logic [2:0] side_pin_i,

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
    output logic tx_full_o,
    output logic tx_empty_o,
    output logic rx_full_o,
    output logic rx_empty_o,

    // execution status
    output logic [2:0] state_o,
    output logic stalled_o,
    output logic done_o,
    output logic fault_o,

    // debug and fault information
    output logic [8:0] pc_o,
    output logic [8:0] fault_pc_o,
    output logic [3:0] fault_code_o,
    output logic [31:0] debug_o
);

    // instruction opcodes
    localparam logic [4:0] OP_HALT = 5'd20;

    // execution states
    localparam logic [2:0] FETCH = 3'd1;

    logic [31:0] instruction;
    logic [4:0] op;
    logic [11:0] delay_field;
    logic [1:0] side;
    logic [12:0] arg;
    logic [3:0] decode_error;
    logic [9:0] next_pc;
    logic [7:0] x;
    logic [7:0] y;
    logic [7:0] osr;
    logic [7:0] isr;
    logic commit;
    logic release_pins;
    logic valid;
    logic last_bit;
    logic test_flag;

    assign debug_o = {isr, osr, y, x};

    // fetch and decode the current instruction
    instruction_fetch fetch_unit (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .disarm_i(disarm_i),
        .advance_i(commit && op != OP_HALT),
        .capture_i(state_o == FETCH),
        .entry_i(entry_i),
        .next_pc_i(next_pc[8:0]),
        .host_en_i(imem_en_i),
        .host_we_i(imem_we_i),
        .host_addr_i(imem_addr_i),
        .host_data_i(imem_data_i),
        .read_data_o(imem_data_o),
        .instruction_o(instruction),
        .pc_o(pc_o),
        .valid_o(valid)
    );

    instruction_decoder decoder (
        .instruction_i(instruction),
        .side_pin_i(side_pin_i),
        .opcode_o(op),
        .delay_o(delay_field),
        .side_o(side),
        .operand_o(arg),
        .error_o(decode_error)
    );

    // resolve the next address before committing the instruction
    branch_unit branch (
        .pc_i(pc_o),
        .opcode_i(op),
        .operand_i(arg),
        .x_i(x),
        .y_i(y),
        .osr_i(osr),
        .isr_i(isr),
        .test_i(test_flag),
        .last_i(last_bit),
        .tx_empty_i(tx_empty_o),
        .rx_full_i(rx_full_o),
        .next_pc_o(next_pc)
    );

    // control instruction timing and handle stalls
    execution_controller controller (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .disarm_i(disarm_i),
        .clear_status_i(clear_status_i),
        .valid_i(valid),
        .pc_i(pc_o),
        .next_pc_i(next_pc),
        .length_i(length_i),
        .limit_i(limit_i),
        .opcode_i(op),
        .delay_i(delay_field),
        .decode_error_i(decode_error),
        .tx_empty_i(tx_empty_o),
        .rx_full_i(rx_full_o),
        .wait_ok_i(sync_o[arg[2:0]] == arg[4]),
        .state_o(state_o),
        .commit_o(commit),
        .release_o(release_pins),
        .stalled_o(stalled_o),
        .done_o(done_o),
        .fault_o(fault_o),
        .fault_pc_o(fault_pc_o),
        .fault_code_o(fault_code_o)
    );

    // update the registers, fifos and pins on commit
    protocol_datapath datapath (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start_i),
        .commit_i(commit),
        .release_i(release_pins),
        .opcode_i(op),
        .operand_i(arg[9:0]),
        .side_i(side),
        .side_pin_i(side_pin_i),
        .init_out_i(init_out_i),
        .init_dir_i(init_dir_i),
        .od_i(od_i),
        .gpio_i(gpio_i),
        .tx_push_i(tx_push_i),
        .rx_pop_i(rx_pop_i),
        .tx_clear_i(tx_clear_i),
        .rx_clear_i(rx_clear_i),
        .tx_data_i(tx_data_i),
        .rx_data_o(rx_data_o),
        .gpio_o(gpio_o),
        .gpio_oe_o(gpio_oe_o),
        .sync_o(sync_o),
        .tx_count_o(tx_count_o),
        .rx_count_o(rx_count_o),
        .tx_empty_o(tx_empty_o),
        .tx_full_o(tx_full_o),
        .rx_empty_o(rx_empty_o),
        .rx_full_o(rx_full_o),
        .x_o(x),
        .y_o(y),
        .osr_o(osr),
        .isr_o(isr),
        .last_o(last_bit),
        .test_o(test_flag)
    );

endmodule

`default_nettype wire
