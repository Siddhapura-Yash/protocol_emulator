## how to write your own assembly program

our processor supports 13 instructions. using these instructions, we can implement different communication protocols.

### 1. instruction format

```asm
instruction operand1, operand2    side operation    d=cycles
```

for example,

```asm
out 1, lsb    side low    d=30
```

- `out` — transmit one bit
- `1` — gpio pin number
- `lsb` — transmit the least significant bit first
- `side low` — simultaneously make the configured side pin low
- `d=30` — execute the next instruction after 30 clock cycles

### 2. available registers

| register | size | purpose |
|---|---|---|
| x | 8 bits | loop counter |
| y | 8 bits | second loop counter |
| osr | 8 bits | holds data to transmit |
| isr | 8 bits | holds received data |

### 3. how to use each instruction

| opcode | example | operation |
|---|---|---|
| 0 | `nop d=30` | wait for 30 cycles |
| 1 | `pin 2, 1` | make gpio 2 high |
| 2 | `dir 2, 1` | configure gpio 2 as output, 0 for input |
| 3 | `out 2, lsb` | transmit one bit from osr through gpio 2 |
| 4 | `in 2, lsb` | receive one bit from gpio 2 into isr |
| 5 | `test 2` | read gpio 2 and store its value in the test flag |
| 6 | `wait 2, 1` | wait until gpio 2 becomes high |
| 7 | `br always, start` | jump to the start label |
| 8 | `ldi x, 8` | load 8 into register x |
| 9 | `djnz x, loop` | decrement x and jump to loop if nonzero |
| 10 | `pull` | load one byte from tx fifo into osr |
| 11 | `push` | write one byte from isr into rx fifo |
| 20 | `halt` | stop program execution |

the minimum instruction duration is 2 cycles.

### 4. conditional branching

```asm
test 2
br t, high_detected
br nt, low_detected
```

| condition | meaning |
|---|---|
| `always` | always jump |
| `t` | test flag is 1 |
| `nt` | test flag is 0 |
| `xz` | x is zero |
| `xnz` | x is nonzero |
| `yz` | y is zero |
| `ynz` | y is nonzero |
| `txne` | tx fifo is not empty |
| `rxspace` | rx fifo has space |
| `txempty` | tx fifo is empty |
| `rxfull` | rx fifo is full |

### 5. side operations

we can perform an additional gpio operation along with the main instruction.

| operation | meaning |
|---|---|
| `side keep` | maintain previous value |
| `side low` | make side pin low |
| `side high` | make side pin high |
| `side toggle` | invert side pin value |

the side pin is configured through a separate configuration register.

### 6. example — generate a 1 mhz clock

assuming a 60 mhz system clock.

```asm
    dir 0, 1            d=2

start:
    pin 0, 1            d=30
    pin 0, 0            d=28
    br always, start    d=2
```

- high duration = 30 cycles
- low duration = 28 + 2 = 30 cycles
- total duration = 60 cycles

therefore, output frequency = 60 mhz / 60 = 1 mhz.

### 7. example — transmit 8 bits

```asm
    dir 0, 1            d=2
    ldi osr, 0xa5       d=2
    ldi x, 8            d=2

loop:
    out 0, lsb          d=10
    djnz x, loop        d=2

    halt
```

this program transmits `0xa5` through gpio 0, one bit every 12 clock cycles.

### 8. converting assembly into machine code

each instruction is 32 bits wide.

| bits | field |
|---|---|
| `[31:27]` | opcode |
| `[26:15]` | delay = d - 2 |
| `[14:13]` | side operation |
| `[12:0]` | operand |

for example,

```asm
pin 0, 1    d=30
```

```text
opcode  = 00001
delay   = 000000011100
side    = 00
operand = 0000000001000
```

combined binary instruction:

```text
00001 000000011100 00 0000000001000
```

hexadecimal equivalent:

```text
080e0008
```

similarly, we convert every instruction into hexadecimal and store it in a `.mem` file. labels such as `start` and `loop` are replaced with their instruction addresses, starting from address 0.

currently, our rtl accepts machine code. we still need to implement an assembler to automatically convert `.asm` files into `.mem` files.
