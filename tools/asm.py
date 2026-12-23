#!/usr/bin/env python3
"""Assembler for the protocol-emulator 32-bit instruction set.

Usage:
    python3 tools/asm.py fw/uart_tx.asm -o programs/uart_tx.mem
    python3 tools/asm.py fw/uart_tx.asm --stdout
    python3 tools/asm.py fw/uart_tx.asm --listing          # address, hex, source
    python3 tools/asm.py fw/spi_master.asm --side-pin 3     # also check side-pin conflicts

Syntax (see how_to_write_asm.md):
    [label:]  mnemonic operand, operand  [side keep|low|high|toggle]  [d=cycles]

* Comments start with //, ; or #.
* `side ...` and `d=...` may appear in either order, after the operands.
* Numbers: decimal, 0x hex or 0b binary.
* If d= is omitted the instruction takes the minimum, 2 cycles.
* Output: one 8-digit hex word per line, suitable for $readmemh.
  The number of instructions is the value to write to the host's PROGRAM_LENGTH register.
"""
from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

OPCODES = {
    "nop": 0, "pin": 1, "dir": 2, "out": 3, "in": 4,
    "test": 5, "wait": 6, "br": 7, "ldi": 8, "djnz": 9,
    "pull": 10, "push": 11, "halt": 20,
}
REGISTERS = {"x": 0, "y": 1, "osr": 2, "isr": 3}
BRANCH_CONDITIONS = {
    "always": 0, "al": 0, "t": 1, "nt": 2, "xz": 3, "xnz": 4,
    "yz": 5, "ynz": 6, "txne": 7, "rxspace": 8, "txempty": 9,
    "rxfull": 10, "isrz": 11, "osrz": 12, "last": 13,
    "nlast": 14, "never": 15,
}
SIDE_OPS = {"keep": 0, "low": 1, "high": 2, "toggle": 3}

MAX_INSTRUCTIONS = 512          # 9-bit program counter
MIN_DELAY, MAX_DELAY = 2, 4097  # delay field stores D - 2 in 12 bits

NUMBER_RE = re.compile(r"^(0[xX][0-9a-fA-F]+|0[bB][01]+|[0-9]+)$")
LABEL_RE = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(.*)$")
DELAY_RE = re.compile(r"(?:^|\s)[dD]\s*=\s*(\S+)\s*$")
SIDE_RE = re.compile(r"(?:^|\s)[sS][iI][dD][eE]\s+(\S+)\s*$")
COMMENT_RE = re.compile(r"//|[;#]")


class AsmError(ValueError):
    """One or more problems in the source. str(e) lists every problem, one per line."""


@dataclass
class Statement:
    line: int
    text: str
    mnemonic: str
    operands: list[str]
    side: str
    delay: int
    address: int = 0


def number(token: str, *, line: int, what: str) -> int:
    token = token.strip()
    if not NUMBER_RE.match(token):
        raise ValueError(f"line {line}: invalid {what} {token!r}; use decimal, 0x hex or 0b binary")
    if token[:2] in ("0x", "0X"):
        return int(token, 16)
    if token[:2] in ("0b", "0B"):
        return int(token, 2)
    return int(token, 10)


def split_operands(text: str) -> list[str]:
    if not text.strip():
        return []
    return [part.strip() for part in text.split(",")]


def parse_source(source: str) -> tuple[list[Statement], dict[str, tuple[int, int]], list[str]]:
    """Return (statements, labels, errors). labels maps lower-case name -> (address, line)."""
    statements: list[Statement] = []
    labels: dict[str, tuple[int, int]] = {}
    errors: list[str] = []
    for line_no, raw in enumerate(source.splitlines(), 1):
        text = COMMENT_RE.split(raw, maxsplit=1)[0].strip()
        if not text:
            continue
        # one or more labels, then optionally an instruction on the same line
        while True:
            match = LABEL_RE.match(text)
            if not match:
                break
            name, text = match.group(1), match.group(2).strip()
            key = name.lower()
            if key in labels:
                errors.append(f"line {line_no}: duplicate label {name!r} (first defined on line {labels[key][1]})")
            else:
                labels[key] = (len(statements), line_no)
        if not text:
            continue
        # trailing modifiers, in either order: "side <op>" and "d=<cycles>"
        delay: int | None = None
        side: str | None = None
        bad = False
        while True:
            dm = DELAY_RE.search(text)
            sm = SIDE_RE.search(text)
            if dm and (not sm or dm.start() >= sm.start()):
                if delay is not None:
                    errors.append(f"line {line_no}: d= given twice"); bad = True
                else:
                    try:
                        delay = number(dm.group(1), line=line_no, what="delay")
                    except ValueError as exc:
                        errors.append(str(exc)); bad = True; delay = MIN_DELAY
                text = text[:dm.start()].strip()
            elif sm:
                if side is not None:
                    errors.append(f"line {line_no}: side given twice"); bad = True
                else:
                    side = sm.group(1).lower()
                    if side not in SIDE_OPS:
                        errors.append(f"line {line_no}: unknown side operation {sm.group(1)!r}; expected keep, low, high or toggle")
                        bad = True; side = "keep"
                text = text[:sm.start()].strip()
            else:
                break
        if not text:
            errors.append(f"line {line_no}: missing instruction")
            continue
        parts = text.split(None, 1)
        mnemonic = parts[0].lower()
        operands = split_operands(parts[1] if len(parts) > 1 else "")
        if mnemonic not in OPCODES:
            errors.append(f"line {line_no}: unknown instruction {parts[0]!r}")
            continue
        if delay is None:
            delay = MIN_DELAY
        if not MIN_DELAY <= delay <= MAX_DELAY:
            errors.append(f"line {line_no}: delay must be in range {MIN_DELAY}..{MAX_DELAY}, got {delay}")
            bad = True
        if bad:
            continue
        statements.append(Statement(line_no, raw.strip(), mnemonic, operands, side or "keep", delay, len(statements)))
    if len(statements) > MAX_INSTRUCTIONS:
        errors.append(f"program has {len(statements)} instructions; maximum is {MAX_INSTRUCTIONS}")
    return statements, labels, errors


def require_count(stmt: Statement, count: int) -> None:
    if len(stmt.operands) != count:
        raise ValueError(f"line {stmt.line}: {stmt.mnemonic} expects {count} operand(s), got {len(stmt.operands)}")


def checked_range(value: int, low: int, high: int, stmt: Statement, what: str) -> int:
    if not low <= value <= high:
        raise ValueError(f"line {stmt.line}: {what} must be in range {low}..{high}, got {value}")
    return value


def resolve_target(token: str, labels: dict[str, tuple[int, int]], stmt: Statement, length: int) -> int:
    key = token.strip().lower()
    if key in labels:
        target = labels[key][0]
        if target >= length:
            raise ValueError(
                f"line {stmt.line}: label {token.strip()!r} is after the last instruction "
                f"(address {target}, program has {length} instructions); the hardware would fault")
        return target
    if NUMBER_RE.match(token.strip()):
        target = number(token, line=stmt.line, what="branch target")
        if target >= length:
            raise ValueError(
                f"line {stmt.line}: branch target {target} is outside the program (0..{length - 1})")
        return target
    raise ValueError(f"line {stmt.line}: unknown label {token.strip()!r}")


def pin_operand(stmt: Statement, token: str) -> int:
    return checked_range(number(token, line=stmt.line, what="pin"), 0, 7, stmt, "pin")


def encode(stmt: Statement, labels: dict[str, tuple[int, int]], length: int) -> int:
    op = OPCODES[stmt.mnemonic]
    side = SIDE_OPS[stmt.side]
    delay_field = stmt.delay - 2
    args = stmt.operands
    operand = 0

    if stmt.mnemonic in ("nop", "pull", "push", "halt"):
        require_count(stmt, 0)
        if stmt.mnemonic == "halt" and side != 0:
            raise ValueError(f"line {stmt.line}: HALT requires side keep")
    elif stmt.mnemonic in ("pin", "dir"):
        require_count(stmt, 2)
        pin = pin_operand(stmt, args[0])
        value = checked_range(number(args[1], line=stmt.line, what="value"), 0, 1, stmt, "value")
        operand = (value << 3) | pin
    elif stmt.mnemonic in ("out", "in"):
        require_count(stmt, 2)
        pin = pin_operand(stmt, args[0])
        order = args[1].lower()
        if order not in ("lsb", "msb"):
            raise ValueError(f"line {stmt.line}: {stmt.mnemonic.upper()} order must be lsb or msb")
        msb_bit = 3 if stmt.mnemonic == "out" else 4
        operand = ((1 if order == "msb" else 0) << msb_bit) | pin
    elif stmt.mnemonic == "test":
        require_count(stmt, 1)
        operand = pin_operand(stmt, args[0])
    elif stmt.mnemonic == "wait":
        require_count(stmt, 2)
        pin = pin_operand(stmt, args[0])
        level = checked_range(number(args[1], line=stmt.line, what="level"), 0, 1, stmt, "level")
        operand = (level << 4) | pin
    elif stmt.mnemonic == "br":
        require_count(stmt, 2)
        cond = args[0].lower()
        if cond not in BRANCH_CONDITIONS:
            raise ValueError(f"line {stmt.line}: unknown branch condition {args[0]!r}")
        operand = (BRANCH_CONDITIONS[cond] << 9) | resolve_target(args[1], labels, stmt, length)
    elif stmt.mnemonic == "ldi":
        require_count(stmt, 2)
        reg = args[0].lower()
        if reg not in REGISTERS:
            raise ValueError(f"line {stmt.line}: unknown register {args[0]!r}; expected x, y, osr or isr")
        imm = checked_range(number(args[1], line=stmt.line, what="immediate"), 0, 255, stmt, "immediate")
        operand = (REGISTERS[reg] << 8) | imm
    elif stmt.mnemonic == "djnz":
        require_count(stmt, 2)
        reg = args[0].lower()
        if reg not in ("x", "y"):
            raise ValueError(f"line {stmt.line}: DJNZ register must be x or y")
        operand = ((1 if reg == "y" else 0) << 9) | resolve_target(args[1], labels, stmt, length)

    return (op << 27) | (delay_field << 15) | (side << 13) | operand


def lint(statements: list[Statement], side_pin: int | None) -> tuple[list[str], list[str]]:
    """Return (errors, warnings) for problems the hardware would hit at run time."""
    errors: list[str] = []
    warnings: list[str] = []
    if statements:
        last = statements[-1]
        ends_ok = last.mnemonic == "halt" or (
            last.mnemonic == "br" and last.operands and last.operands[0].lower() in ("always", "al"))
        if not ends_ok:
            warnings.append(
                f"line {last.line}: the last instruction is '{last.mnemonic}'. Every instruction except HALT needs a "
                f"valid next instruction; running off the end of the program is a hardware fault (code 3).")
    if side_pin is not None:
        for stmt in statements:
            if stmt.mnemonic in ("pin", "dir", "out") and stmt.side != "keep" and len(stmt.operands) >= 1:
                try:
                    pin = int(stmt.operands[0], 0)
                except ValueError:
                    continue
                if pin == side_pin:
                    errors.append(
                        f"line {stmt.line}: '{stmt.mnemonic} {pin}' with side {stmt.side} writes pin {pin} twice "
                        f"(side pin is {side_pin}); the hardware raises a pin-conflict fault (code 4)")
    return errors, warnings


def assemble_with_warnings(source: str, side_pin: int | None = None) -> tuple[list[int], list[str], list[Statement]]:
    statements, labels, errors = parse_source(source)
    words: list[int] = []
    length = len(statements)
    for stmt in statements:
        try:
            words.append(encode(stmt, labels, length))
        except ValueError as exc:
            errors.append(str(exc))
    lint_errors, warnings = lint(statements, side_pin)
    errors.extend(lint_errors)
    if errors:
        def line_of(message: str) -> int:
            found = re.match(r"line (\d+):", message)
            return int(found.group(1)) if found else 10**9
        raise AsmError("\n".join(sorted(errors, key=line_of)))
    return words, warnings, statements


def assemble(source: str, side_pin: int | None = None) -> list[int]:
    return assemble_with_warnings(source, side_pin)[0]


def main(argv: Iterable[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("input", type=Path, help="input assembly (.asm) file")
    parser.add_argument("-o", "--output", type=Path, help="output .mem file (default: input with .mem suffix)")
    parser.add_argument("--stdout", action="store_true", help="print machine code to standard output")
    parser.add_argument("--listing", action="store_true", help="print address, hex word and source for each instruction")
    parser.add_argument("--side-pin", type=int, choices=range(8), metavar="0-7",
                        help="the side-pin CSR value; enables the pin-conflict check")
    args = parser.parse_args(argv)
    try:
        words, warnings, statements = assemble_with_warnings(args.input.read_text(encoding="utf-8"), args.side_pin)
    except AsmError as exc:
        print(f"assembler: {len(str(exc).splitlines())} error(s) in {args.input}:", file=sys.stderr)
        for message in str(exc).splitlines():
            print(f"  {message}", file=sys.stderr)
        return 1
    except OSError as exc:
        print(f"assembler: error: {exc}", file=sys.stderr)
        return 1
    for message in warnings:
        print(f"assembler: warning: {message}", file=sys.stderr)
    rendered = "".join(f"{word:08X}\n" for word in words)
    if args.listing:
        for stmt, word in zip(statements, words):
            print(f"{stmt.address:3d}: {word:08X}  {stmt.text}")
    if args.stdout:
        sys.stdout.write(rendered)
    else:
        output = args.output or args.input.with_suffix(".mem")
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(rendered, encoding="ascii")
        print(f"Assembled {len(words)} instruction(s) -> {output}  (set PROGRAM_LENGTH = {len(words)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
