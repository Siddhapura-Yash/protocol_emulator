// I2C master demonstration: START, one byte, read the ACK bit, STOP. About 100 kHz at a 60 MHz core clock.
//   GPIO 0 = SCL, GPIO 1 = SDA.
//
// Host setup before START (CSR addresses are in REFERENCE.md):
//   OPEN_DRAIN     (08) = 0x03   both pins open-drain. Writing 1 RELEASES the line (the external pull-up
//                                makes it high); writing 0 pulls it low. Needs external pull-up resistors.
//   PROGRAM_LENGTH (04) = 25
//   Nothing else is required: the program releases both lines before enabling the outputs, so the bus
//   sees no glitch at start-up.
//
// What it sends: ONE byte, 0xA5, straight after START. On a real I2C bus the first byte after START is
// the device address plus the R/W bit, so 0xA5 means address 0x52, R/W = 1 (a read request). To address
// your own device change the `ldi osr` value to (7-bit address << 1) | 0 for a write.
// The ACK bit is pushed to the RX FIFO: read RX_DATA (0C): 0 = the device acknowledged, 1 = no ACK.
//
// Timing (60 MHz core clock, 1 clock = 16.7 ns): SCL low 300 clocks (5.0 us), high 300 clocks (5.0 us).
// Standard-mode minimums: low 4.7 us (282 clocks), high 4.0 us (240 clocks), START hold 4.0 us,
// STOP set-up 4.0 us, bus-free before START 4.7 us. Scale the d= values if the core clock is not 60 MHz.
// Not included: repeated START, reading data from the device, 10-bit addressing, multi-master.

    ldi osr, 0xA5     d=2       // byte to send
    ldi x, 8          d=2       // eight data bits
    pin 0, 1          d=2       // SCL value = released (output not enabled yet)
    pin 1, 1          d=2       // SDA value = released
    dir 0, 1          d=2       // enable SCL output (stays released: value is 1)
    dir 1, 1          d=300     // enable SDA output; bus-free time before START
    wait 0, 1         d=2       // do not start while a slave is holding SCL low
    pin 1, 0          d=250     // START: SDA falls while SCL is high; hold before SCL falls

i2c_bit_loop:
    pin 0, 0          d=20      // SCL low
    out 1, msb        d=280     // next data bit on SDA while SCL is low (SCL low = 20 + 280 clocks)
    pin 0, 1          d=2       // SCL released: rising edge, the slave samples SDA
    wait 0, 1         d=296     // wait until SCL is really high (clock stretching), then hold
    djnz x, i2c_bit_loop d=2    // SCL high = 2 + 296 + 2 clocks

    pin 0, 0          d=20      // 9th clock: SCL low
    pin 1, 1          d=280     // release SDA so the slave can pull it low to acknowledge
    pin 0, 1          d=2       // SCL released: ACK clock high
    wait 0, 1         d=146     // wait for SCL high and for the slave's ACK to settle
    in 1, msb         d=150     // sample SDA in the middle of the high time: 0 = ACK, 1 = NACK
    push              d=2       // ACK bit (the whole ISR is 0 or 1) -> RX FIFO

    pin 0, 0          d=20      // STOP: SCL low
    pin 1, 0          d=280     // SDA low while SCL is low
    pin 0, 1          d=2       // SCL released
    wait 0, 1         d=248     // SCL high for >= 4.0 us before SDA rises
    pin 1, 1          d=300     // STOP: SDA rises while SCL is high; then bus-free time
    halt              d=2
