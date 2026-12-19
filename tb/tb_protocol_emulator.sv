`timescale 1ns/1ps
`default_nettype none

module tb_protocol_emulator;

    // host register addresses
    localparam logic [7:0] CONTROL        = 8'h00;
    localparam logic [7:0] IMEM_ADDR      = 8'h02;
    localparam logic [7:0] IMEM_DATA      = 8'h03;
    localparam logic [7:0] PROGRAM_LENGTH = 8'h04;
    localparam logic [7:0] INITIAL_OUT    = 8'h06;
    localparam logic [7:0] INITIAL_DIR    = 8'h07;
    localparam logic [7:0] OPEN_DRAIN     = 8'h08;
    localparam logic [7:0] TIMEOUT_LIMIT  = 8'h0a;
    localparam logic [7:0] TX_DATA        = 8'h0b;
    localparam logic [7:0] RX_DATA        = 8'h0c;
    localparam logic [7:0] FAULT_INFO     = 8'h0f;

    // control register commands
    localparam logic [31:0] START    = 32'd1;
    localparam logic [31:0] DISARM   = 32'd2;
    localparam logic [31:0] VALIDATE = 32'd32;

    // clock, reset and spi signals
    logic clk = 0;
    logic rst_n = 0;
    logic ena = 1;
    logic csn = 1;
    logic sclk = 0;
    logic mosi = 0;

    // gpio and status signals
    logic [7:0] pins = 8'h04;

    wire [7:0] status;
    wire [7:0] data_out;
    wire [7:0] oe;
    wire [7:0] inputs = {5'b0, mosi, sclk, csn};

    logic [31:0] clock_code [0:2];
    logic [31:0] uart_code [0:6];

    integer i;
    logic [31:0] tmp;

    // connect the testbench through the external pins
    tt_um_protocol_emulator dut (
        .clk(clk),
        .rst_n(rst_n),
        .ena(ena),
        .ui_in(inputs),
        .uo_out(status),
        .uio_in(pins),
        .uio_out(data_out),
        .uio_oe(oe)
    );

    always #8.333 clk = ~clk;

    function automatic [7:0] crc8(input logic [39:0] msg);
        integer n;
        logic [7:0] c;
        begin
            c = 0;
            for (n = 39; n >= 0; n = n - 1)
                c = ((c[7] ^ msg[n]) ? 8'h07 : 8'h00) ^ (c << 1);
            crc8 = c;
        end
    endfunction

    // host drives on falling edges, samples on rising edges. no dut internals.
    task automatic transfer(
        input logic [7:0] cmd,
        input logic [31:0] value,
        input logic bad_crc,
        input logic [7:0] expected_status,
        output logic [31:0] result
    );
        logic [103:0] packet;
        logic [47:0] response;
        integer i;
        begin
            packet   = {cmd, value, crc8({cmd, value}) ^ {7'b0, bad_crc}, 56'd0};
            response = 0;
            repeat (12) @(negedge clk);
            csn = 0;
            for (i = 103; i >= 0; i = i - 1) begin
                mosi = packet[i];
                repeat (10) @(negedge clk);
                sclk     = 1;
                response = {response[46:0], status[0]};
                repeat (10) @(negedge clk);
                sclk = 0;
            end
            repeat (10) @(negedge clk);
            csn = 1;
            if (response[7:0] !== crc8(response[47:8]) ||
                response[47:40] !== expected_status)
                $fatal(1, "SPI cmd %h response %h, expected status %h", cmd, response, expected_status);
            result = response[39:8];
        end
    endtask

    task automatic wr(
        input logic [7:0] addr,
        input logic [31:0] value
    );
        logic [31:0] ignored;
        begin
            transfer(8'h80 | addr, value, 0, 0, ignored);
        end
    endtask

    task automatic check_read(
        input logic [7:0] addr,
        input logic [31:0] expected
    );
        logic [31:0] val;
        begin
            transfer(addr, 0, 0, 0, val);
            if (val !== expected) $fatal(1, "read %h expected %h got %h", addr, expected, val);
        end
    endtask

    task automatic load_word(
        input integer index,
        input logic [31:0] word
    );
        begin
            wr(IMEM_ADDR, index);
            wr(IMEM_DATA, word);
        end
    endtask

    // check every clock of the start, data and stop bits
    task automatic check_uart(
        input logic [7:0] byte_in
    );
        logic [9:0] frame;
        integer n;
        begin
            frame = {1'b1, byte_in, 1'b0};
            for (n = 0; n < 5210; n = n + 1) begin
                if (oe !== 8'h01 || data_out[0] !== frame[n / 521])
                    $fatal(1, "UART byte %h mismatch at cycle %0d", byte_in, n);
                @(negedge clk);
            end
        end
    endtask

    // load both programs from the host one word at a time
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("build/ppe.vcd");
            $dumpvars(0, tb_protocol_emulator);
        end
        $readmemh("programs/clock_1mhz.mem", clock_code);
        $readmemh("programs/uart_tx.mem", uart_code);
        repeat (5) @(negedge clk);
        rst_n = 1;
        repeat (8) @(negedge clk);
        if (oe !== 0) $fatal(1, "GPIO driven at reset");

        // reject a corrupted command without changing the direction register
        transfer(8'h87, 255, 1, 1, tmp);
        check_read(INITIAL_DIR, 0);

        // check three periods of the 1 mhz clock
        for (i = 0; i < 3; i = i + 1) load_word(i, clock_code[i]);
        check_read(IMEM_DATA, clock_code[2]);
        wr(PROGRAM_LENGTH, 3);
        wr(INITIAL_DIR, 1);
        wr(CONTROL, VALIDATE);
        $display("PASS reset, SPI CRC rejection and instruction readback");

        fork
            begin
                wr(CONTROL, START);
            end
            begin
                while (oe[0] !== 1 || data_out[0] !== 1) @(negedge clk);
                for (integer t = 0; t < 180; t = t + 1) begin
                    if (data_out[0] !== ((t % 60) < 30) || oe !== 1)
                        $fatal(1, "clock mismatch at %0d", t);
                    @(negedge clk);
                end
            end
        join

        $display("PASS square wave: three periods of 30 high + 30 low");

        wr(CONTROL, DISARM);

        // transmit two consecutive bytes and wait for an empty fifo
        for (i = 0; i < 7; i = i + 1) load_word(i, uart_code[i]);
        wr(PROGRAM_LENGTH, 7);
        wr(INITIAL_OUT, 1);
        wr(TX_DATA, 32'hA5);
        wr(TX_DATA, 32'h39);
        wr(CONTROL, VALIDATE);

        fork
            begin
                wr(CONTROL, START);
            end
            begin
                while (oe[0] !== 1 || data_out[0] !== 1) @(negedge clk);
                while (data_out[0] !== 0) @(negedge clk);
                check_uart(8'hA5);
                check_uart(8'h39);
            end
        join

        if (!status[5] || data_out[0] !== 1 || status[4]) $fatal(1, "PULL idle");
        $display("PASS UART A5 39: 521 clocks/bit, stall with TX high");

        wr(CONTROL, DISARM);

        // gpio2 is high. wait, test, branch over invalid opcode, shift and push.
        load_word(0, 32'h30000012);
        load_word(1, 32'h28000002);
        load_word(2, 32'h38000204);
        load_word(3, 32'hF8000000);
        load_word(4, 32'h20000012);
        load_word(5, 32'h58000000);
        load_word(6, 32'h00004000);  // nop side high releases od pin 0
        load_word(7, 32'hA0000000);
        wr(PROGRAM_LENGTH, 8);
        wr(INITIAL_OUT, 0);
        wr(OPEN_DRAIN, 1);
        wr(CONTROL, VALIDATE);
        wr(CONTROL, START);
        if (status[7] !== 1 || status[3] !== 1 || oe !== 0 || data_out[0] !== 0)
            $fatal(1, "RX/HALT or open drain failure");
        check_read(RX_DATA, 1);
        transfer(RX_DATA, 0, 0, 6, tmp);
        $display("PASS WAIT TEST BR IN PUSH, empty RX, side output and HALT");

        wr(CONTROL, DISARM);

        // force a timeout on an empty transmit fifo
        load_word(0, 32'h50004000);  // pull with side high must block
        load_word(1, 32'hA0000000);
        wr(PROGRAM_LENGTH, 2);
        wr(OPEN_DRAIN, 0);
        wr(TIMEOUT_LIMIT, 4);
        wr(CONTROL, VALIDATE);
        wr(CONTROL, START);
        if (status[4] !== 1 || oe !== 0) $fatal(1, "timeout release");
        check_read(FAULT_INFO, 5);
        $display("PASS timeout fault and pin release");
        $display("ALL BASIC TESTS PASSED");
        $finish;
    end

    initial begin
        // stop the simulation if the testbench gets stuck
        repeat (300000) @(posedge clk);
        $fatal(1, "testbench watchdog");
    end

endmodule

`default_nettype wire
