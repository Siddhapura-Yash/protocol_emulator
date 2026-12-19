`timescale 1ns/1ps
`default_nettype none

module tt_um_protocol_emulator(
    // host and status pins
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,

    // bidirectional protocol pins
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,

    // project enable and reset
    input wire ena,
    input wire clk,
    input wire rst_n
);

    wire reset_n = rst_n && ena;
    (* ASYNC_REG = "TRUE" *) logic reset_meta, reset_sync;

    // assert reset immediately and release it after two clocks
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            reset_meta <= 0;
            reset_sync <= 0;
        end else begin
            reset_meta <= 1;
            reset_sync <= reset_meta;
        end
    end

    // release all pins when the project is deselected
    wire [7:0] oe;

    assign uio_oe = oe & {8{reset_n}};

    protocol_emulator_top dut (
        .clk_i(clk),
        .rstn_i(reset_sync),
        .csn_i(ui_in[0]),
        .sclk_i(ui_in[1]),
        .mosi_i(ui_in[2]),
        .miso_o(uo_out[0]),
        .irq_o(uo_out[1]),
        .busy_o(uo_out[2]),
        .done_o(uo_out[3]),
        .fault_o(uo_out[4]),
        .stalled_o(uo_out[5]),
        .tx_space_o(uo_out[6]),
        .rx_available_o(uo_out[7]),
        .gpio_i(uio_in),
        .gpio_o(uio_out),
        .gpio_oe_o(oe)
    );

    wire _unused = &{1'b0, ui_in[7:3]};

endmodule

`default_nettype wire
