`timescale 1ns/1ps
`default_nettype none

module gpio_controller(
    input logic clk_i,
    input logic rstn_i,

    // execution control
    input logic start_i,
    input logic commit_i,
    input logic release_i,
    input logic serial_i,

    // pin configuration and inputs
    input logic [7:0] init_out_i,
    input logic [7:0] init_dir_i,
    input logic [7:0] od_i,
    input logic [7:0] gpio_i,
    input logic [2:0] side_pin_i,

    // decoded instruction
    input logic [4:0] opcode_i,
    input logic [3:0] operand_i,
    input logic [1:0] side_i,

    // sampled inputs and pad control
    output logic [7:0] sync_o,
    output logic [7:0] gpio_o,
    output logic [7:0] gpio_oe_o
);

    // instruction opcodes
    localparam logic [4:0] OP_PIN = 5'd1;
    localparam logic [4:0] OP_DIR = 5'd2;
    localparam logic [4:0] OP_OUT = 5'd3;

    // side operations
    localparam logic [1:0] LOW    = 2'd1;
    localparam logic [1:0] HIGH   = 2'd2;
    localparam logic [1:0] TOGGLE = 2'd3;

    (* ASYNC_REG = "TRUE" *) logic [7:0] meta, synced;

    logic [7:0] value;
    logic [7:0] direction;
    logic [7:0] next_value;
    logic [7:0] next_dir;

    assign sync_o = synced;

    // synchronize the external pins even while the engine is stalled
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            meta   <= 0;
            synced <= 0;
        end else begin
            meta   <= gpio_i;
            synced <= meta;
        end
    end

    always @* begin
        next_value = value;
        next_dir   = direction;
        if (start_i) begin
            next_value = init_out_i;
            next_dir   = init_dir_i;
        end else if (commit_i) begin
            case (opcode_i)
                OP_PIN: next_value[operand_i[2:0]] = operand_i[3];
                OP_DIR: next_dir[operand_i[2:0]] = operand_i[3];
                OP_OUT: next_value[operand_i[2:0]] = serial_i;
                default: ;
            endcase
            case (side_i)
                LOW:    next_value[side_pin_i] = 0;
                HIGH:   next_value[side_pin_i] = 1;
                TOGGLE: next_value[side_pin_i] = !value[side_pin_i];
                default: ;
            endcase
        end
    end
    // physical data and oe are captured on the very same commit edge.
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            value     <= 0;
            direction <= 0;
            gpio_o    <= 0;
            gpio_oe_o <= 0;
        end else if (release_i) begin
            direction <= 0;
            gpio_oe_o <= 0;
            gpio_o    <= 0;
        end else if (start_i || commit_i) begin
            value     <= next_value;
            direction <= next_dir;
            gpio_o    <= next_value & ~od_i;
            gpio_oe_o <= next_dir & ~(od_i & next_value);
        end
    end

endmodule

`default_nettype wire
