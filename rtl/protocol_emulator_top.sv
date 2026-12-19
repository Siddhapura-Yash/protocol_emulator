`timescale 1ns/1ps
`default_nettype none

module protocol_emulator_top(
    input logic clk_i,
    input logic rstn_i,

    // host spi interface
    input logic csn_i,
    input logic sclk_i,
    input logic mosi_i,
    output logic miso_o,

    // status outputs
    output logic irq_o,
    output logic busy_o,
    output logic done_o,
    output logic fault_o,
    output logic stalled_o,
    output logic tx_space_o,
    output logic rx_available_o,

    // protocol pins
    input logic [7:0] gpio_i,
    output logic [7:0] gpio_o,
    output logic [7:0] gpio_oe_o
);

    // execution states
    localparam logic [2:0] FETCH   = 3'd1;
    localparam logic [2:0] EXECUTE = 3'd2;

    logic req;
    logic wr;
    logic rsp;
    logic start;
    logic disarm;
    logic clear_status;
    logic tx_clear;
    logic rx_clear;
    logic tx_push;
    logic rx_pop;
    logic imem_en;
    logic imem_we;
    logic tx_full;
    logic tx_empty;
    logic rx_full;
    logic rx_empty;
    logic [7:0] addr;
    logic [7:0] status;
    logic [7:0] init_out;
    logic [7:0] init_dir;
    logic [7:0] od;
    logic [7:0] rx_data;
    logic [7:0] synced;
    logic [31:0] wdata;
    logic [31:0] rdata;
    logic [31:0] imem_data;
    logic [31:0] debug_data;
    logic [8:0] imem_addr;
    logic [8:0] entry;
    logic [8:0] pc;
    logic [8:0] fault_pc;
    logic [9:0] length;
    logic [2:0] side_pin;
    logic [2:0] state;
    logic [23:0] limit;
    logic [4:0] tx_count;
    logic [4:0] rx_count;
    logic [3:0] fault_code;

    assign busy_o         = state == FETCH || state == EXECUTE;
    assign tx_space_o     = !tx_full;
    assign rx_available_o = !rx_empty;
    assign irq_o          = done_o || fault_o || rx_available_o;

    // convert spi frames to register transactions
    host_spi host (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .csn_i(csn_i),
        .sclk_i(sclk_i),
        .mosi_i(mosi_i),
        .miso_o(miso_o),
        .req_o(req),
        .write_o(wr),
        .addr_o(addr),
        .wdata_o(wdata),
        .rsp_i(rsp),
        .status_i(status),
        .rdata_i(rdata)
    );

    // load the program and configure the engine
    csr_controller csr (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .req_i(req),
        .write_i(wr),
        .addr_i(addr),
        .wdata_i(wdata),
        .rsp_o(rsp),
        .status_o(status),
        .rdata_o(rdata),
        .start_o(start),
        .disarm_o(disarm),
        .clear_status_o(clear_status),
        .tx_clear_o(tx_clear),
        .rx_clear_o(rx_clear),
        .tx_push_o(tx_push),
        .rx_pop_o(rx_pop),
        .imem_en_o(imem_en),
        .imem_we_o(imem_we),
        .imem_addr_o(imem_addr),
        .entry_o(entry),
        .length_o(length),
        .init_out_o(init_out),
        .init_dir_o(init_dir),
        .od_o(od),
        .side_pin_o(side_pin),
        .limit_o(limit),
        .imem_data_i(imem_data),
        .debug_i(debug_data),
        .rx_data_i(rx_data),
        .sync_i(synced),
        .tx_count_i(tx_count),
        .rx_count_i(rx_count),
        .tx_empty_i(tx_empty),
        .tx_full_i(tx_full),
        .rx_empty_i(rx_empty),
        .rx_full_i(rx_full),
        .stalled_i(stalled_o),
        .done_i(done_o),
        .fault_i(fault_o),
        .pc_i(pc),
        .fault_pc_i(fault_pc),
        .fault_code_i(fault_code),
        .state_i(state)
    );

    // execute the loaded program
    protocol_engine engine (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .start_i(start),
        .disarm_i(disarm),
        .clear_status_i(clear_status),
        .entry_i(entry),
        .imem_addr_i(imem_addr),
        .length_i(length),
        .imem_en_i(imem_en),
        .imem_we_i(imem_we),
        .imem_data_i(wdata),
        .imem_data_o(imem_data),
        .limit_i(limit),
        .init_out_i(init_out),
        .init_dir_i(init_dir),
        .od_i(od),
        .gpio_i(gpio_i),
        .side_pin_i(side_pin),
        .tx_push_i(tx_push),
        .rx_pop_i(rx_pop),
        .tx_clear_i(tx_clear),
        .rx_clear_i(rx_clear),
        .tx_data_i(wdata[7:0]),
        .rx_data_o(rx_data),
        .gpio_o(gpio_o),
        .gpio_oe_o(gpio_oe_o),
        .sync_o(synced),
        .tx_count_o(tx_count),
        .rx_count_o(rx_count),
        .tx_full_o(tx_full),
        .tx_empty_o(tx_empty),
        .rx_full_o(rx_full),
        .rx_empty_o(rx_empty),
        .state_o(state),
        .stalled_o(stalled_o),
        .done_o(done_o),
        .fault_o(fault_o),
        .pc_o(pc),
        .fault_pc_o(fault_pc),
        .fault_code_o(fault_code),
        .debug_o(debug_data)
    );

endmodule

`default_nettype wire
