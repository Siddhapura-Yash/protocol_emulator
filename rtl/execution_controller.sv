`timescale 1ns/1ps
`default_nettype none

module execution_controller(
    input logic clk_i,
    input logic rstn_i,

    // command interface
    input logic start_i,
    input logic disarm_i,
    input logic clear_status_i,

    // instruction and address checks
    input logic valid_i,
    input logic [8:0] pc_i,
    input logic [9:0] next_pc_i,
    input logic [9:0] length_i,
    input logic [23:0] limit_i,
    input logic [4:0] opcode_i,
    input logic [11:0] delay_i,
    input logic [3:0] decode_error_i,

    // resource status
    input logic tx_empty_i,
    input logic rx_full_i,
    input logic wait_ok_i,

    // execution control
    output logic [2:0] state_o,
    output logic commit_o,
    output logic release_o,
    output logic stalled_o,
    output logic done_o,
    output logic fault_o,

    // fault information
    output logic [8:0] fault_pc_o,
    output logic [3:0] fault_code_o
);

    // instruction opcodes
    localparam logic [4:0] OP_WAIT = 5'd6;
    localparam logic [4:0] OP_PULL = 5'd10;
    localparam logic [4:0] OP_PUSH = 5'd11;
    localparam logic [4:0] OP_HALT = 5'd20;

    // execution states
    localparam logic [2:0] IDLE    = 3'd0;
    localparam logic [2:0] FETCH   = 3'd1;
    localparam logic [2:0] EXECUTE = 3'd2;
    localparam logic [2:0] HALTED  = 3'd3;
    localparam logic [2:0] FAULT   = 3'd4;

    // fault codes
    localparam logic [3:0] F_NONE    = 4'd0;
    localparam logic [3:0] F_PC      = 4'd3;
    localparam logic [3:0] F_TIMEOUT = 4'd5;
    localparam logic [3:0] F_STATE   = 4'd6;

    logic delay_ready;
    logic expired;
    logic resource_ready;
    logic [3:0] error;

    wire eligible = state_o == EXECUTE && valid_i && delay_ready && !disarm_i;
    wire pc_ok    = opcode_i == OP_HALT || next_pc_i < length_i;

    // instruction spacing and resource timeout use separate counters
    delay_counter delay_unit (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .clear_i(start_i || disarm_i),
        .load_i(commit_o),
        .execute_i(state_o == EXECUTE),
        .delay_i(delay_i),
        .ready_o(delay_ready)
    );

    timeout_counter timeout_unit (
        .clk_i(clk_i),
        .rstn_i(rstn_i),
        .stalled_i(stalled_o),
        .limit_i(limit_i),
        .expired_o(expired)
    );

    // wait for the fifo or pin only when the current instruction needs it
    always_comb begin
        case (opcode_i)
            OP_PULL: resource_ready = !tx_empty_i;
            OP_PUSH: resource_ready = !rx_full_i;
            OP_WAIT: resource_ready = wait_ok_i;
            default: resource_ready = 1;
        endcase
    end

    // commit once when the instruction is legal and its resource is ready
    assign stalled_o = eligible && decode_error_i == F_NONE && pc_ok && !resource_ready;
    assign commit_o  = eligible && decode_error_i == F_NONE && pc_ok && resource_ready;

    always_comb begin
        // reject an invalid next address before the current instruction changes any outputs
        error = F_NONE;
        if (state_o > FAULT) error = F_STATE;
        else if (eligible) begin
            if (decode_error_i != F_NONE) error = decode_error_i;
            else if (!pc_ok) error = F_PC;
            else if (expired) error = F_TIMEOUT;
        end
    end

    assign release_o = disarm_i || error != F_NONE;

    // disarm has priority over normal execution
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            state_o      <= IDLE;
            fault_pc_o   <= 0;
            fault_code_o <= F_NONE;
            done_o       <= 0;
            fault_o      <= 0;
        end else begin
            if (clear_status_i || start_i) begin
                done_o       <= 0;
                fault_o      <= 0;
                fault_pc_o   <= 0;
                fault_code_o <= F_NONE;
            end
            if (disarm_i) state_o <= IDLE;
            else if (error != F_NONE) begin
                state_o      <= FAULT;
                fault_pc_o   <= pc_i;
                fault_code_o <= error;
                done_o       <= 0;
                fault_o      <= 1;
            end else begin
                case (state_o)
                    IDLE, HALTED: if (start_i) state_o <= FETCH;
                    FETCH: state_o <= EXECUTE;
                    EXECUTE: if (commit_o) begin
                        if (opcode_i == OP_HALT) begin
                            state_o <= HALTED;
                            done_o  <= 1;
                        end else state_o <= FETCH;
                    end
                    FAULT: state_o <= FAULT;
                    default: state_o <= FAULT;
                endcase
            end
        end
    end

endmodule

`default_nettype wire
