`timescale 1ns/1ps
`default_nettype none
// one request per asserted clock, registered response on the following cycle.
module csr_controller(
    input logic clk_i,
    input logic rstn_i,

    // host request
    input logic req_i,
    input logic write_i,
    input logic [7:0] addr_i,
    input logic [31:0] wdata_i,

    // host response
    output logic rsp_o,
    output logic [7:0] status_o,
    output logic [31:0] rdata_o,

    // engine control
    output logic start_o,
    output logic disarm_o,
    output logic clear_status_o,

    // fifo control
    output logic tx_clear_o,
    output logic rx_clear_o,
    output logic tx_push_o,
    output logic rx_pop_o,

    // program memory
    output logic imem_en_o,
    output logic imem_we_o,
    output logic [8:0] imem_addr_o,
    output logic [8:0] entry_o,
    output logic [9:0] length_o,

    // pin and timeout configuration
    output logic [7:0] init_out_o,
    output logic [7:0] init_dir_o,
    output logic [7:0] od_o,
    output logic [2:0] side_pin_o,
    output logic [23:0] limit_o,

    // readback data
    input logic [31:0] imem_data_i,
    input logic [31:0] debug_i,
    input logic [7:0] rx_data_i,
    input logic [7:0] sync_i,

    // fifo status
    input logic [4:0] tx_count_i,
    input logic [4:0] rx_count_i,
    input logic tx_empty_i,
    input logic tx_full_i,
    input logic rx_empty_i,
    input logic rx_full_i,

    // execution status
    input logic stalled_i,
    input logic done_i,
    input logic fault_i,
    input logic [8:0] pc_i,
    input logic [8:0] fault_pc_i,
    input logic [3:0] fault_code_i,
    input logic [2:0] state_i
);

    // execution states
    localparam logic [2:0] IDLE    = 3'd0;
    localparam logic [2:0] FETCH   = 3'd1;
    localparam logic [2:0] EXECUTE = 3'd2;
    localparam logic [2:0] HALTED  = 3'd3;
    localparam logic [2:0] FAULT   = 3'd4;

    // host response codes
    localparam logic [7:0] OK        = 8'd0;
    localparam logic [7:0] BAD_ADDR  = 8'd2;
    localparam logic [7:0] BUSY      = 8'd3;
    localparam logic [7:0] RANGE_ERR = 8'd4;
    localparam logic [7:0] FULL_ERR  = 8'd5;
    localparam logic [7:0] EMPTY_ERR = 8'd6;
    localparam logic [7:0] BAD_CFG   = 8'd7;

    logic sealed;
    logic mem_read_q;
    logic [31:0] read_word;
    logic [31:0] read_q;
    logic [7:0] err;

    wire idle       = state_i == IDLE;
    wire busy       = state_i == FETCH || state_i == EXECUTE;
    wire good_image = length_o != 0 && length_o <= 10'd512 && {1'b0, entry_o} < length_o;
    wire ready      = (idle || state_i == HALTED) && sealed && good_image;

    // check the address and permissions before issuing a command
    always @* begin
        read_word = 0;
        err       = OK;
        if (write_i) begin
            case (addr_i)
                0: case (wdata_i)
                    1: if (!ready) err = BAD_CFG;
                    2: err = OK;
                    4, 8: if (!idle) err = BUSY;
                    16: if (busy || state_i == FAULT) err = BUSY;
                    32: if (!idle || !good_image) err = BAD_CFG;
                    default: err = BAD_CFG;
                endcase
                2, 5: if (|wdata_i[31:9]) err = RANGE_ERR;
                3: err = OK;
                4: if (wdata_i > 512) err = RANGE_ERR;
                6, 7, 8: if (|wdata_i[31:8]) err = RANGE_ERR;
                9: if (|wdata_i[31:3]) err = RANGE_ERR;
                10: if (|wdata_i[31:24]) err = RANGE_ERR;
                11: if (tx_full_i) err = FULL_ERR;
                default: err = BAD_ADDR;
            endcase
            if (addr_i >= 2 && addr_i <= 10 && !idle) err = BUSY;
        end else begin
            case (addr_i)
                1: read_word = {23'b0, state_i, sealed, stalled_i, fault_i, done_i, busy, ready};
                2: read_word[8:0] = imem_addr_o;
                3: if (busy) err = BUSY;
                4: read_word[9:0] = length_o;
                5: read_word[8:0] = entry_o;
                6: read_word[7:0] = init_out_o;
                7: read_word[7:0] = init_dir_o;
                8: read_word[7:0] = od_o;
                9: read_word[2:0] = side_pin_o;
                10: read_word[23:0] = limit_o;
                12: if (rx_empty_i) err = EMPTY_ERR;
                    else read_word[7:0] = rx_data_i;
                13: read_word = {12'd0, rx_full_i, rx_empty_i, tx_full_i, tx_empty_i,
                                 3'd0, rx_count_i, 3'd0, tx_count_i};
                14: read_word[8:0] = pc_i;
                15: read_word[12:0] = {fault_pc_i, fault_code_i};
                16: read_word[7:0] = sync_i;
                17: read_word = debug_i;
                default: err = BAD_ADDR;
            endcase
        end
    end

    // only accepted requests can change the engine or either fifo
    wire accept  = req_i && err == OK;
    wire wr      = accept && write_i;
    wire command = wr && addr_i == 0;

    assign start_o        = command && wdata_i[0];
    assign disarm_o       = command && wdata_i[1];
    assign tx_clear_o     = command && wdata_i[2];
    assign rx_clear_o     = command && wdata_i[3];
    assign clear_status_o = command && wdata_i[4];
    assign tx_push_o      = wr && addr_i == 11;
    assign rx_pop_o       = accept && !write_i && addr_i == 12;
    assign imem_en_o      = accept && addr_i == 3;
    assign imem_we_o      = wr && addr_i == 3;
    assign rdata_o        = mem_read_q ? imem_data_i : read_q;

    // register the response and invalidate the image when code or bounds change
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            sealed      <= 0;
            length_o    <= 0;
            entry_o     <= 0;
            imem_addr_o <= 0;
            init_out_o  <= 0;
            init_dir_o  <= 0;
            od_o        <= 0;
            side_pin_o  <= 0;
            limit_o     <= 0;
            rsp_o       <= 0;
            status_o    <= OK;
            read_q      <= 0;
            mem_read_q  <= 0;
        end else begin
            rsp_o      <= req_i;
            mem_read_q <= imem_en_o && !write_i;
            if (req_i) begin
                status_o <= err;
                read_q   <= read_word;
            end
            if (wr) begin
                case (addr_i)
                    0: if (wdata_i[5]) sealed <= 1;
                    2: imem_addr_o <= wdata_i[8:0];
                    3: sealed <= 0;
                    4: begin
                        length_o <= wdata_i[9:0];
                        sealed   <= 0;
                    end
                    5: begin
                        entry_o <= wdata_i[8:0];
                        sealed  <= 0;
                    end
                    6: init_out_o <= wdata_i[7:0];
                    7: init_dir_o <= wdata_i[7:0];
                    8: od_o <= wdata_i[7:0];
                    9: side_pin_o <= wdata_i[2:0];
                    10: limit_o <= wdata_i[23:0];
                    default: ;
                endcase
            end
        end
    end

endmodule

`default_nettype wire
