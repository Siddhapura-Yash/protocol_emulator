# Protocol-emulator assembler

`tools/asm.py` translates the readable assembly syntax in `how_to_write_asm.md`
into 32-bit hexadecimal words for `$readmemh` files such as `programs/*.mem`.
It needs only Python 3.9 or newer.

## Usage

```bash
python3 tools/asm.py fw/uart_tx.asm -o programs/uart_tx.mem
python3 tools/asm.py fw/uart_tx.asm --listing --stdout   # address, hex word and source line
python3 tools/asm.py fw/spi_master.asm --side-pin 3      # also check for side-pin conflicts
python3 -m unittest discover -s tests -t . -v            # run the tests from the repository root
```

On success it prints the instruction count, which is the value the host writes to
`PROGRAM_LENGTH` (CSR 04). It lists every error in the file at once, sorted by line.

## Syntax

```asm
label:
    ldi x, 8              d=2
    out 0, lsb            side low d=10     // side and d= may be in either order
    djnz x, label         d=2
```

- Comments start with `//`, `;` or `#`.
- Labels are case-insensitive, may stand alone or share a line with an instruction,
  and resolve to instruction addresses starting at 0.
- Numbers are decimal, `0x` hex or `0b` binary. Negative numbers and `_` are rejected.
- `d=` is the total instruction duration in clocks, 2 to 4097. If omitted it is 2.
- `side keep|low|high|toggle` defaults to `keep`. The side pin itself is a host CSR (09).
- Mnemonics: `nop pin dir out in test wait br ldi djnz pull push halt`.
- Branch conditions: `always` (or `al`) `t nt xz xnz yz ynz txne rxspace txempty rxfull isrz osrz last nlast never`.
- Registers for `ldi`: `x y osr isr`. `djnz` takes `x` or `y`.

## Encoding

```text
[31:27] opcode (5 bits)
[26:15] delay field = D - 2 (12 bits)
[14:13] side operation (2 bits): 0 keep, 1 low, 2 high, 3 toggle
[12:0]  operand (13 bits)
```

Opcodes, operand fields and conditions are those of `REFERENCE.md` and
`rtl/instruction_decoder.sv` / `rtl/branch_unit.sv`.

## What the assembler checks, and what it does not

Checked, with a line number in the message:

- unknown instructions, registers, conditions, labels and side operations; duplicate labels;
- wrong operand counts; pins outside 0..7; values outside their field; `d=` outside 2..4097;
- branch targets (labels or numbers) outside the program, including a label placed after
  the last instruction. The hardware faults with code 3 (invalid PC) on these;
- more than 512 instructions;
- `HALT` with a side operation (hardware fault, code 2);
- with `--side-pin N`: a `pin`/`dir`/`out` that writes pin N while also using a side operation
  (hardware fault, code 4).

Warned about: a last instruction that is neither `halt` nor `br always`
(execution would run off the end of the program).

Not checked, so test in simulation: protocol timing, `wait` conditions that never become true,
FIFO behaviour, and anything that depends on the host's CSR settings.

## Host steps for every program

1. Disarm; write instruction words with CSR 02 (address) then 03 (data), one pair per word.
2. Write `PROGRAM_LENGTH` (04), entry (05, 0 for all current programs), initial pin values
   (06), directions (07), open-drain mask (08), side pin (09).
3. Write TX bytes (0B) if the program uses `pull`.
4. Command 32 (validate), then 1 (start). See `REFERENCE.md`.

Each `fw/*.asm` file lists the exact host settings it needs in its header.
