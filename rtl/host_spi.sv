`timescale 1ns/1ps
`default_nettype none
// mode 0, msb first, oversampled. cs stays low for 104 sclk periods.
// 48 request bits, 8 turnaround bits, 48 response bits.
// crc-8, polynomial 0x07, initial 0, no reflection or final xor.
module host_spi(
    input logic clk_i,
    input logic rstn_i,

    // spi interface
    input logic csn_i,
    input logic sclk_i,
    input logic mosi_i,
    output logic miso_o,

    // register request
    output logic req_o,
    output logic write_o,
    output logic [7:0] addr_o,
    output logic [31:0] wdata_o,

    // register response
    input logic rsp_i,
    input logic [7:0] status_i,
    input logic [31:0] rdata_i
);

    // host response codes
    localparam logic [7:0] BAD_CRC = 8'd1;

    (* ASYNC_REG = "TRUE" *) logic [2:0] meta, sampled;

    logic prev_clk;
    logic [6:0] count;
    logic [39:0] request;
    logic [39:0] reply;
    logic [7:0] crc;
    logic [7:0] reply_crc;
    logic [6:0] check_byte;

    wire csn  = sampled[2];
    wire rise = sampled[1] && !prev_clk;
    wire fall = !sampled[1] && prev_clk;
    wire mosi = sampled[0];

    // update the crc one bit at a time
    function automatic [7:0] step_crc(input [7:0] c, input logic b);
        step_crc = {c[6:0], 1'b0} ^ ((c[7] ^ b) ? 8'h07 : 8'h00);
    endfunction

    assign write_o = request[39];
    assign addr_o  = {1'b0, request[38:32]};
    assign wdata_o = request[31:0];

    // synchronize the host signals before detecting clock edges
    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            meta     <= 3'b100;
            sampled  <= 3'b100;
            prev_clk <= 0;
        end else begin
            meta     <= {csn_i, sclk_i, mosi_i};
            sampled  <= meta;
            prev_clk <= sampled[1];
        end
    end

    always_ff @(posedge clk_i or negedge rstn_i) begin
        if (!rstn_i) begin
            count      <= 0;
            crc        <= 0;
            check_byte <= 0;
            request    <= 0;
            reply      <= 0;
            reply_crc  <= 0;
            miso_o     <= 0;
            req_o      <= 0;
        end else begin
            req_o <= 0;
            if (csn) begin
                count      <= 0;
                crc        <= 0;
                check_byte <= 0;
                reply_crc  <= 0;
                miso_o     <= 0;
            end else begin
                if (rsp_i) reply <= {status_i, rdata_i};

                // sample the command and check its crc before issuing a request
                if (rise && count < 104) begin
                    count <= count + 1'b1;
                    if (count < 40) begin
                        request <= {request[38:0], mosi};
                        crc     <= step_crc(crc, mosi);
                    end else if (count < 48) begin
                        check_byte <= {check_byte[5:0], mosi};
                        if (count == 47) begin
                            if ({check_byte[6:0], mosi} == crc) req_o <= 1;
                            else reply <= {BAD_CRC, 32'b0};
                        end
                    end
                end

                // shift out the response after the eight turnaround clocks
                if (fall) begin
                    if (count >= 56 && count < 96) begin
                        miso_o    <= reply[39];
                        reply_crc <= step_crc(reply_crc, reply[39]);
                        reply     <= {reply[38:0], 1'b0};
                    end else if (count >= 96 && count < 104) begin
                        miso_o    <= reply_crc[7];
                        reply_crc <= {reply_crc[6:0], 1'b0};
                    end else miso_o <= 0;
                end
            end
        end
    end

endmodule

`default_nettype wire
