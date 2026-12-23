// Continuous UART transmitter on GPIO 0: 8 data bits, LSB first, one start bit, one stop bit, no parity.
// Timing: 521 core clocks per bit = 115200 baud at a 60 MHz core clock (delays taken from
// programs/uart_tx.mem, which the team testbench checks cycle by cycle).
//
// Host setup before START (CSR addresses are in REFERENCE.md):
//   PROGRAM_LENGTH (04) = 7
//   INITIAL_OUT    (06) = 0x01   so the line idles high before the first start bit
//   INITIAL_DIR    (07) = 0x01   GPIO 0 is an output
//   TX_DATA        (0B) = one write per byte to send; the program waits (stalls) on `pull` when the FIFO is empty

start:
    pull              d=2       // wait for and load next TX FIFO byte into OSR
    ldi x, 8          d=2       // eight data bits
    pin 0, 0          d=521     // start bit (low)

uart_bit_loop:
    out 0, lsb        d=519     // send one data bit, then shift OSR right
    djnz x, uart_bit_loop d=2   // 519 + 2 = 521 clocks per bit

    pin 0, 1          d=515     // stop bit (high)
    br always, start  d=2       // transmit the next queued byte
