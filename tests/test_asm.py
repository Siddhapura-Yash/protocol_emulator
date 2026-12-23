import unittest
from pathlib import Path

from tools.asm import AsmError, assemble, assemble_with_warnings

ROOT = Path(__file__).resolve().parent.parent


def hexes(source, **kw):
    return [f"{word:08X}" for word in assemble(source, **kw)]


# Words stored in the team's programs/*.mem (simulated by the team's testbench).
CLOCK_MEM = ["080E0008", "080D0000", "38000000"]
UART_MEM = ["50000000", "40000008", "09038000", "19028000", "48000003", "09008008", "38000000"]

# The program from README.md, exactly as written there (uses // comments).
README_UART = """
start:
    pull                d=2     // take one byte from the queue
    ldi x, 8            d=2     // a byte has eight bits
    pin 0, 0            d=521   // start by driving pin 0 low

loop:
    out 0, lsb          d=519   // send the rightmost bit and shift right
    djnz x, loop        d=2     // subtract one from x and repeat if x is not zero

    pin 0, 1            d=515   // drive pin 0 high for the stop bit
    br always, start    d=2     // go back for the next byte
"""


class GoldenTests(unittest.TestCase):
    def test_clock_matches_known_mem(self):
        self.assertEqual(hexes((ROOT / "fw/clock_1mhz.asm").read_text()), CLOCK_MEM)

    def test_uart_matches_known_mem(self):
        self.assertEqual(hexes((ROOT / "fw/uart_tx.asm").read_text()), UART_MEM)

    def test_readme_listing_assembles_to_known_mem(self):
        self.assertEqual(hexes(README_UART), UART_MEM)

    def test_words_hand_assembled_in_team_testbench(self):
        # tb/tb_protocol_emulator.sv loads these words by hand; the assembler must give the same.
        source = """
            wait 2, 1
            test 2
            br t, 4
            nop
            in 2, msb
            push
            nop side high
            halt
        """
        self.assertEqual(hexes(source), [
            "30000012", "28000002", "38000204", "00000000", "20000012", "58000000", "00004000", "A0000000"])
        self.assertEqual(hexes("pull side high\nhalt"), ["50004000", "A0000000"])

    def test_doc_worked_example(self):
        # how_to_write_asm.md section 8: pin 0, 1 d=30 -> 080e0008
        self.assertEqual(hexes("pin 0, 1 d=30\nhalt"), ["080E0008", "A0000000"])

    def test_every_firmware_file_assembles_without_warnings(self):
        for path in sorted((ROOT / "fw").glob("*.asm")):
            words, warnings, _ = assemble_with_warnings(path.read_text())
            self.assertTrue(words, path.name)
            self.assertEqual(warnings, [], path.name)


    def test_program_length_quoted_in_each_header_is_correct(self):
        # The host must write PROGRAM_LENGTH = number of instructions; keep the comments honest.
        import re
        for path in sorted((ROOT / "fw").glob("*.asm")):
            text = path.read_text()
            quoted = re.search(r"PROGRAM_LENGTH \(04\) = (\d+)", text)
            self.assertIsNotNone(quoted, path.name)
            self.assertEqual(int(quoted.group(1)), len(assemble(text)), path.name)


class SyntaxTests(unittest.TestCase):
    def test_ldi_x_and_djnz_label(self):
        words = assemble("ldi x, 8\nloop:\nout 0, lsb d=10\ndjnz x, loop\nhalt")
        self.assertEqual(words, [0x40000008, 0x18040000, 0x48000001, 0xA0000000])

    def test_side_operation(self):
        self.assertEqual(hexes("pin 0, 1 side high d=2\nhalt"), ["08004008", "A0000000"])

    def test_side_and_delay_in_either_order(self):
        a = assemble("out 0, lsb side low d=10\nhalt")
        b = assemble("out 0, lsb d=10 side low\nhalt")
        self.assertEqual(a, b)
        self.assertEqual(a[0], 0x18042000)

    def test_comment_styles(self):
        self.assertEqual(hexes("nop // a\nnop ; b\nnop # c\nhalt"), ["00000000"] * 3 + ["A0000000"])

    def test_labels_case_insensitive_same_line_and_alone(self):
        self.assertEqual(hexes("Top: nop\nbr always, TOP"), ["00000000", "38000000"])
        self.assertEqual(hexes("a: // only a label\nnop\nbr always, a"), ["00000000", "38000000"])

    def test_forward_label(self):
        self.assertEqual(hexes("br always, end\nnop\nend:\nhalt"), ["38000002", "00000000", "A0000000"])

    def test_numbers(self):
        self.assertEqual(hexes("ldi x, 0b101\nldi y, 0xFF\nldi osr, 010\nhalt")[:3], ["40000005", "400001FF", "4000020A"])

    def test_default_delay_is_two(self):
        self.assertEqual(assemble("nop\nhalt")[0] >> 15 & 0xFFF, 0)

    def test_delay_limits(self):
        self.assertEqual(assemble("nop d=4097\nhalt")[0] >> 15 & 0xFFF, 4095)
        for bad in ("nop d=1", "nop d=4098", "nop d=0"):
            with self.assertRaises(ValueError):
                assemble(bad + "\nhalt")


class ErrorTests(unittest.TestCase):
    def assertRejects(self, source, fragment):
        with self.assertRaises(AsmError) as ctx:
            assemble(source)
        self.assertIn(fragment, str(ctx.exception))

    def test_unknown_register(self):
        self.assertRejects("ldi z, 1\nhalt", "unknown register")

    def test_duplicate_label_any_case(self):
        self.assertRejects("again:\nnop\nAGAIN:\nhalt", "duplicate label")

    def test_label_after_last_instruction(self):
        self.assertRejects("br always, done\nnop\ndone:", "after the last instruction")

    def test_numeric_target_outside_program(self):
        self.assertRejects("br always, 500\nhalt", "outside the program")

    def test_unknown_label(self):
        self.assertRejects("br always, nowhere\nhalt", "unknown label")

    def test_ranges(self):
        self.assertRejects("pin 8, 1\nhalt", "pin must be in range 0..7")
        self.assertRejects("pin 0, 2\nhalt", "value must be in range 0..1")
        self.assertRejects("ldi x, 256\nhalt", "immediate must be in range 0..255")
        self.assertRejects("ldi x, -1\nhalt", "invalid immediate")
        self.assertRejects("wait 0, 2\nhalt", "level must be in range 0..1")

    def test_operand_counts_and_names(self):
        self.assertRejects("pull 3\nhalt", "expects 0 operand")
        self.assertRejects("pin 0 1\nhalt", "expects 2 operand")
        self.assertRejects("out 0, middle\nhalt", "lsb or msb")
        self.assertRejects("djnz osr, 0\nhalt", "x or y")
        self.assertRejects("br sometimes, 0\nhalt", "unknown branch condition")
        self.assertRejects("frobnicate\nhalt", "unknown instruction")
        self.assertRejects("nop side lwo\nhalt", "unknown side operation")

    def test_halt_requires_side_keep(self):
        self.assertRejects("halt side high", "HALT requires side keep")

    def test_underscores_rejected(self):
        self.assertRejects("ldi x, 1_0\nhalt", "invalid immediate")

    def test_all_errors_reported_together_in_line_order(self):
        with self.assertRaises(AsmError) as ctx:
            assemble("pin 9, 1\nldi q, 1\nnope\nhalt")
        lines = str(ctx.exception).splitlines()
        self.assertEqual([l.split(":")[0] for l in lines], ["line 1", "line 2", "line 3"])

    def test_too_many_instructions(self):
        self.assertRejects("nop\n" * 513, "maximum is 512")
        self.assertEqual(len(assemble("nop\n" * 511 + "halt")), 512)


class LintTests(unittest.TestCase):
    def test_warns_when_program_can_run_off_the_end(self):
        _, warnings, _ = assemble_with_warnings("nop\nnop")
        self.assertEqual(len(warnings), 1)
        self.assertIn("code 3", warnings[0])

    def test_no_warning_for_halt_or_unconditional_loop(self):
        self.assertEqual(assemble_with_warnings("nop\nhalt")[1], [])
        self.assertEqual(assemble_with_warnings("a:\nnop\nbr always, a")[1], [])

    def test_side_pin_conflict_is_an_error_when_side_pin_known(self):
        with self.assertRaises(AsmError) as ctx:
            assemble("pin 3, 1 side low\nhalt", side_pin=3)
        self.assertIn("pin-conflict", str(ctx.exception))
        # a different pin, or no side operation, is fine
        self.assertEqual(len(assemble("pin 2, 1 side low\nhalt", side_pin=3)), 2)
        self.assertEqual(len(assemble("pin 3, 1\nhalt", side_pin=3)), 2)


if __name__ == "__main__":
    unittest.main()
