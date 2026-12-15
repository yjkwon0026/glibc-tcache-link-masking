"""Regression checks for the narrow instruction recognizer and solver gate."""
import unittest
import compiler_check as check


class CompilerCheck(unittest.TestCase):
    def test_bad_return_is_rejected(self):
        for text in ("0 <mask>:\n 0: UNKNOWN\n 1: ret", "0 <mask>:\n 0: mov rax,rdi"):
            with self.assertRaises(ValueError):
                check.decode(text)

    def test_unknown_sequence_rejected(self):
        with self.assertRaises(ValueError):
            check.expression("mov rax,rdi;ret")

    def test_mismatch_is_detected(self):
        # A put selector is not a valid implementation of the head selector.
        value = check.expression("xor eax,eax;test si,si;cmovne rax,rdi;ret")
        with self.assertRaises(ValueError):
            check.verify({"head": value})
        check.verify({"put": value})

    def test_generic_c_is_rejected_for_bmi(self):
        with self.assertRaises(ValueError):
            check.instructions({"mask": "mov rax,rdi;mov ecx,esi;shr rax,cl;ret"}, True)


if __name__ == "__main__":
    unittest.main()
