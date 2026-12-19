# Technical reference

[Back to the quick start](README.md)

## Integration

Use tt_um_protocol_emulator for the external wrapper, protocol_emulator_top for
the SPI-connected design with an already synchronized reset, or protocol_engine
with direct controls. When bypassing the CSR block the caller must enforce all
access checks, pulse start only in IDLE/HALTED with a valid image, allow RAM
writes only in IDLE, and keep configuration stable during execution.
The wrapper asserts reset asynchronously on deselection or external reset and
releases it synchronously. Reload after reset. Memory contents are unspecified
until written. The SRAM is inferred with one registered synchronous read port.
Foundry macro binding, layout, clock closure and board validation remain open.

| Port | Assignment |
|---|---|
| ui_in[0:2] in ascending index order | CS_n, SCLK, MOSI |
| ui_in[7:3] | unused |
| uo_out[0] | dedicated MISO, driven low while deselected by CS |
| uo_out[1] | IRQ = done OR fault OR RX available |
| uo_out[2] through [7] | busy, done, fault, stalled, TX space, RX available |
| uio[7:0] | GPIO 0–7 with per-pin OE and optional open drain |

### Host SPI

Use mode 0, MSB first. Hold CS low for one 13-byte transaction. Use at least
10 core clocks per SCLK half-period, before the first rising edge, after the
last falling edge and between transactions. At 60 MHz the test uses 3 MHz SPI.
The host should start slower until actual board timing is established.

| Byte index | MOSI | MISO |
|---|---|---|
| 0 | Write bit 7, word address bits 6:0 | ignore |
| 1–4 | Big-endian 32-bit data, zero for reads | ignore |
| 5 | CRC of bytes 0–4 | ignore |
| 6 | Dummy | ignore |
| 7 | Dummy | Status |
| 8–11 | Dummy | Big-endian result |
| 12 | Dummy | CRC of response bytes 7–11 |

CRC-8 polynomial 0x07, initial zero, no reflection or final XOR. Status codes
0–7 mean OK, bad CRC, bad address/access, busy, range error, TX full, RX empty,
invalid configuration. A good request executes after bit 48. Ending the frame
after that does not undo the access. Avoid blind retransmission of FIFO accesses
after losing a reply. An incomplete request before bit 48 has no effect.
Extra clocks after 104 are ignored until CS rises.

### CSR word addresses in hex

| Addr | Access | Function |
|---|---|---|
| 00 | W | One command per write. 1 start, 2 disarm, 4 clear TX, 8 clear RX, 16 clear status, 32 validate program. Values decimal. |
| 01 | R | Bits 0–5 ready, busy, done, fault, stalled, valid. Bits 8:6 state. |
| 02 | RW | Instruction address, 9 bits. No auto-increment. |
| 03 | RW | 32-bit instruction data. Writes invalidate program. |
| 04 | RW | Length 1–512. Zero disables validation. |
| 05 | RW | Entry address below length. |
| 06–08 | RW | Initial GPIO values, direction, open-drain mask. Each 8 bits. |
| 09 | RW | Side pin, 0–7. |
| 0A | RW | Stall timeout in clocks, 24 bits. Zero disables. |
| 0B | W | TX FIFO byte, low 8 bits. |
| 0C | R | RX FIFO head, pops on success. |
| 0D | R | TX count [4:0], RX count [12:8], TX empty/full [16]/[17], RX empty/full [18]/[19]. |
| 0E | R | Current PC |
| 0F | R | Fault PC [12:4], code [3:0]. Codes 0–6 indicate none, opcode, operand, address, pin conflict, timeout or invalid state. |
| 10 | R | Synchronized GPIO |
| 11 | R | From MSB to LSB, ISR, OSR, Y, X |

Disarm before programming. Write addresses 02 then 03 for every word, read
back as needed, set length and entry, set pin controls and load TX. For both
samples entry is zero and direction is 1. Clock uses length 3 and initial
value 0. UART uses length 7 and initial value 1. Write command 32 then 1.
Validation checks range only. Host must initialize all words below length.
Disarm preserves FIFOs and sticky flags. Clear FIFOs only in IDLE. Disarm
before clearing a fault. START clears flags and working state, preserving FIFOs.
HALT holds outputs. Fault and DISARM release the pins.

## Instruction encoding

Bits 31:27 select opcode, 26:15 store D minus 2, 14:13 select side
(keep/low/high/toggle), and 12:0 hold the operand. Reserved bits must be zero.
D includes the next SRAM read and fetch. A stall adds clocks before commit.
A side action is atomic with a successful instruction, including untaken BR.
HALT requires KEEP. Writing the same pin twice faults. Every executed
instruction except HALT must have a valid successor below length.

| Op (decimal) | Operand encoding |
|---|---|
| 0 NOP | zero |
| 1 PIN, 2 DIR | bit 3 value/enable, bits 2:0 pin |
| 3 OUT | bit 3 MSB-first, bits 2:0 pin |
| 4 IN | bit 4 MSB-first, bits 2:0 pin |
| 5 TEST | bits 2:0 pin |
| 6 WAIT | bit 4 expected level, bits 2:0 pin |
| 7 BR | bits 12:9 condition, 8:0 absolute PC |
| 8 LDI | bits 9:8 select X/Y/OSR/ISR, 7:0 byte |
| 9 DJNZ | bit 9 selects Y instead of X, 8:0 absolute PC |
| 10 PULL, 11 PUSH, 20 HALT | zero |

BR conditions 0–15 are AL, T, NT, XZ, XNZ, YZ, YNZ, TXNE, RXSPACE, TXEMPTY,
RXFULL, ISRZ, OSRZ, LAST, NLAST, NEVER. DJNZ wraps at eight bits. PULL waits
for TX data, PUSH waits for RX space. GPIO inputs use two synchronizer stages.
The basic tests do not cover every opcode combination, protocol or timing corner.
