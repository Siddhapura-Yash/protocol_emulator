# Pmod and pin interface notes

Pmod is a standard peripheral-connector family. This file records the chip-side signals, how each
`fw/*.asm` example uses them, and what is still unknown. **The physical mapping from `uio[7:0]` to
Pmod connector pins depends on the board and has not been supplied yet, so no connector pinout is
given here.** Do not guess it from the signal numbers.

## Chip-side signals (from `REFERENCE.md`)

| Signal | Direction | Function |
|---|---|---|
| `ui_in[0]` | in | host SPI `CS_n` |
| `ui_in[1]` | in | host SPI `SCLK` |
| `ui_in[2]` | in | host SPI `MOSI` |
| `ui_in[7:3]` | in | unused |
| `uo_out[0]` | out | host SPI `MISO` (driven low while CS_n is high) |
| `uo_out[1]` | out | IRQ = done OR fault OR RX data available |
| `uo_out[2]` to `uo_out[7]` | out | busy, done, fault, stalled, TX space, RX available |
| `uio[7:0]` | in/out | GPIO 0 to 7 of the programmable engine; each has its own output enable and an optional open-drain mode |

Host SPI is mode 0, MSB first, 13-byte transactions with CRC-8; see `REFERENCE.md`. It is how the
program is loaded. It is separate from the SPI the engine can generate on the GPIOs.

## GPIO assignment used by the example programs

| Program | GPIO 0 | GPIO 1 | GPIO 2 | Open-drain mask (CSR 08) |
|---|---|---|---|---|
| `uart_tx.asm` | TX | not used | not used | 0x00 |
| `clock_1mhz.asm` | clock out | not used | not used | 0x00 |
| `spi_master.asm` | SCLK | MOSI | CS (active low) | 0x00 |
| `i2c_master.asm` | SCL | SDA | not used | 0x03, with external pull-ups |

The assignment is only a software convention. Any program may use any GPIO.

## Protocol wiring checklist

- **UART:** connect GPIO 0 to the receiver's RX and join the grounds. 115200 baud, 8 data bits,
  no parity, 1 stop bit, assuming a 60 MHz core clock. This is a transmit-only example, so there is no RX pin.
- **SPI:** SCLK, MOSI and CS as in the table. MISO is not implemented in the example; a read-capable
  program would use `in` on another GPIO. Mode 0. SCLK is 5 MHz at a 60 MHz core clock; slow it down with
  larger `d=` values if the peripheral cannot cope.
- **I2C:** SCL and SDA need pull-up resistors to the bus voltage (commonly 2.2 k to 10 k for 100 kHz); the
  chip only releases or pulls down. The example runs at about 100 kHz at a 60 MHz core clock.
- **All:** connect grounds, and confirm the peripheral's supply and logic levels match the chip's I/O voltage.

## Still needed before any hardware test (owner: board/physical-design pod)

1. Which Pmod connector and board revision will be used.
2. The mapping from connector pins to `uio[0]` to `uio[7]`, `ui_in` and `uo_out`.
3. Ground and supply pins and the permitted voltages.
4. The actual core clock frequency on the board. The example delays assume 60 MHz.
5. Which specific Pmod modules will be connected and their signal requirements.

Update this file with the confirmed mapping before connecting hardware.
