// SPI mode 0 (CPOL=0, CPHA=0), 8-bit, transmit-only demonstration. Sends 0xA5, MSB first.
//   GPIO 0 = SCLK, GPIO 1 = MOSI, GPIO 2 = active-low chip select (CS).
// MISO is not sampled. SCLK period is 12 core clocks (5 MHz at 60 MHz). MOSI changes 4 clocks
// before each rising edge and holds for 8 clocks after it.
// Slow the clock by raising the d= values in spi_bit_loop if the peripheral needs it.
//
// Host setup before START (CSR addresses are in REFERENCE.md):
//   PROGRAM_LENGTH (04) = 15
//   INITIAL_DIR    (07) = 0x00   leave it at 0: the program enables the three outputs itself, after
//                                setting each pin's value, so CS is never driven low by accident.
//                                (If you do set INITIAL_DIR bit 2, also set INITIAL_OUT bit 2 = 1
//                                so CS starts high.)

    pin 2, 1          d=2       // CS value = high (output not enabled yet)
    pin 0, 0          d=2       // SCLK value = low (idle level for mode 0)
    dir 2, 1          d=2       // enable CS output (high)
    dir 0, 1          d=2       // enable SCLK output (low)
    dir 1, 1          d=2       // enable MOSI output
    ldi osr, 0xA5     d=2       // byte to send
    ldi x, 8          d=2       // eight bits
    pin 2, 0          d=10      // select the peripheral (CS low)

spi_bit_loop:
    pin 0, 0          d=2       // SCLK low
    out 1, msb        d=4       // present next bit on MOSI while SCLK is low
    pin 0, 1          d=4       // SCLK rising edge: the peripheral samples MOSI here
    djnz x, spi_bit_loop d=2

    pin 0, 0          d=2       // SCLK back to idle (low)
    pin 2, 1          d=2       // deselect the peripheral (CS high)
    halt              d=2
