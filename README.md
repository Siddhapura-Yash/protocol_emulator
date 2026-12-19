# programmable protocol engine

this project shows how a chip can send data by changing a pin between high (1) and low (0) at the right time.

the same hardware runs two small programs. the first makes a pin go high and low at a steady rate. the second uses that pin to send bytes using uart, a way of sending data one bit at a time.

## run your first simulation

you can try this on your computer without a board. you need verilator 5, make and a c++20 compiler. on ubuntu, you can install them with this command.

```bash
sudo apt install verilator make g++
```

extract the zip, open a terminal in the folder containing the Makefile and run

```bash
make
```

the testbench acts like a device connected to the chip. it loads the programs, sends data and checks what comes out of the pins. look for this line near the end.

```text
ALL BASIC TESTS PASSED
```

## how does the chip send a byte?

the testbench uses spi, a separate connection, to load two things into the chip.

| what goes in | where it goes | what it does |
|---|---|---|
| the uart program | instruction memory | tells the chip how to send a byte |
| the bytes `0xa5` and `0x39` | transmit queue (tx fifo) | gives the chip the data to send, in order |

once the program starts, the chip sends both bytes through pin 0. when the queue is empty, the pin stays high until another byte arrives. you can keep sending bytes without reloading the program.

## how does the loop work?

here are the seven instructions in `programs/uart_tx.mem`, written in a readable form. the file itself stores them as hexadecimal numbers.

```asm
start:
    pull                d=2     // take one byte from the queue
    ldi x, 8            d=2     // a byte has eight bits
    pin 0, 0            d=521   // start by driving pin 0 low

loop:
    out 0, lsb          d=519   // send the rightmost bit and shift right
    djnz x, loop        d=2     // subtract one from x and repeat if x is not zero

    pin 0, 1            d=515   // drive pin 0 high for the stop bit
    br always, start    d=2     // go back for the next byte
```

`x` starts at 8. after the first bit, it drops to 7. after the eighth bit, it reaches 0, so the chip leaves the loop.

**why 519 and 2?** `d` tells the chip how many clock cycles to allow before the next instruction. at 60 mhz and 115200 baud, one bit lasts about 521 cycles. sending the bit takes 519 cycles and checking the counter takes 2. together they give us 521.

a **side operation** lets an instruction change a second pin at the same time. for example, an spi program can send a bit on one pin while driving a clock pin low. this uart program only needs one output pin.

## see the signals

if you have gtkwave installed, run

```bash
make waves
gtkwave build/ppe.vcd
```

open `tb_protocol_emulator` and add `clk`, `oe[0]` and `data_out[0]`. if you see an 8-bit signal, expand it to find bit 0. zoom in where `oe[0]` first goes high. you should see the first program hold the output high for 30 clocks and low for 30 clocks. the next time the output is enabled, you'll see the uart program.

## try a small change

open `tb/tb_protocol_emulator.sv`. change `wr(TX_DATA, 32'hA5)` to `wr(TX_DATA, 32'h41)` and `check_uart(8'hA5)` to `check_uart(8'h41)`. update the printed test message from `A5 39` to `41 39` too. run `make` again. the first byte now represents the letter A. the uart program stays the same.

see the [technical reference](REFERENCE.md) for the pin connections, registers and instruction format.
