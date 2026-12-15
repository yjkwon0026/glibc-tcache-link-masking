"""Compare six isolated x86-64 helper wrappers with their bit-vector contracts.

Only explicit, complete instruction sequences are accepted. Their return-value
semantics are manually modeled, as in security/terminal.smt2. We trust objdump,
the ABI, this allowlist and Z3. This does not cover caller code or concurrency.
"""
import re
import subprocess
import sys
from pathlib import Path


PRELUDE = """(set-logic QF_BV)
(declare-const word (_ BitVec 64))
(declare-const arg (_ BitVec 64))
(define-fun n () (_ BitVec 64) ((_ zero_extend 48) ((_ extract 15 0) arg)))
(define-fun s () (_ BitVec 64) ((_ zero_extend 32) ((_ extract 31 0) arg)))
(define-fun lo () (_ BitVec 64) ((_ zero_extend 32) ((_ extract 31 0) word)))
(define-fun zero () (_ BitVec 64) (_ bv0 64))
(define-fun one () (_ BitVec 64) (_ bv1 64))
(define-fun nz () Bool (distinct n zero))
(define-fun keep ((cf Bool)) (_ BitVec 64) (bvand word (bvneg (ite cf one zero))))
"""
CONTRACTS = {
    "head": "(ite (bvugt n one) word zero)",
    "put": "(ite nz word zero)",
    "refill": "(ite nz word zero)",
    "mask": "(bvlshr word s)",
    "selector": "(bvadd (_ bv12 64) ((_ zero_extend 60) ((_ extract 15 12) word)))",
    "arena": "(bvadd (_ bv12 64) ((_ zero_extend 60) ((_ extract 29 26) word)))",
}


def expressions():
    # CL and SHRX both use the low six shift bits for a 64-bit operand.
    mask = "(bvlshr word (bvand arg (_ bv63 64)))"
    tests = {
        "mov rax,rdi;mov ecx,esi;shr rax,cl;ret": mask,
        "mov ecx,esi;mov rax,rdi;shr rax,cl;ret": mask,
        "mov esi,esi;shrx rax,rdi,rsi;ret": mask,
        "mov eax,esi;shrx rax,rdi,rax;ret": mask,
        "xor eax,eax;cmp si,0x1;seta al;neg rax;and rax,rdi;ret": "(keep (bvugt n one))",
        "xor eax,eax;cmp si,0x1;cmova rax,rdi;ret": "(ite (bvugt n one) word zero)",
        "xor eax,eax;test esi,0xfffe;cmovne rax,rdi;ret":
            "(ite (= (bvand arg (_ bv65534 64)) zero) zero word)",
        "neg si;sbb rax,rax;and rax,rdi;ret": "(keep nz)",
        "xor eax,eax;test si,si;cmovne rax,rdi;ret": "(ite (= n zero) zero word)",
    }
    for reg in ("si", "cx"):
        prefix = f"movzx e{reg},si;"
        tests[prefix + f"mov eax,0x1;cmp rax,r{reg};sbb rax,rax;and rax,rdi;ret"] = (
            "(keep (bvult one n))")
        # BLSI sets CF on nonzero input. Its 32-bit result zero extends.
        blsi = prefix + f"blsi eax,e{reg};"
        tests[blsi + "sbb rax,rax;and rax,rdi;ret"] = "(keep nz)"
        tests[blsi + "cmovb rax,rdi;ret"] = "(ite nz word (bvand n (bvneg n)))"
    for k in (12, 26):
        for reg, value in (("edi", "lo"), ("rdi", "word"), ("rax", "word")):
            prefix = "mov rax,rdi;" if reg == "rax" else ""
            suffix = "and eax,0xf;add rax,0xc" if reg == "rax" else "and edi,0xf;lea rax,[rdi+0xc]"
            tests[f"{prefix}shr {reg},{hex(k)};{suffix};ret"] = (
                f"(bvadd (_ bv12 64) (bvand (bvlshr {value} (_ bv{k} 64)) (_ bv15 64)))")
    return tests


SEQUENCES = expressions()


def expression(code):
    if code not in SEQUENCES:
        raise ValueError(f"unsupported helper sequence {code!r}")
    return SEQUENCES[code]


def decode(text):
    """Read objdump -d -M intel --no-show-raw-insn, excluding post-return padding."""
    functions = {}
    name = None
    for line in text.splitlines():
        symbol = re.fullmatch(r"[0-9a-f]+ <(\w+)>:", line)
        if symbol:
            if name or symbol[1] in functions or symbol[1] not in CONTRACTS:
                raise ValueError(f"unexpected symbol {line}")
            name, code = symbol[1], []
        elif name:
            insn = re.fullmatch(r"\s*[0-9a-f]+:\s+(.+)", line)
            if not insn:
                raise ValueError(f"unrecognized disassembly {line}")
            code.append(" ".join(insn[1].split()))
            if code[-1] == "ret":
                # CET landing pad has no effect on the returned value.
                functions[name] = ";".join(code).removeprefix("endbr64;")
                name = None
    if name or functions.keys() != CONTRACTS.keys():
        raise ValueError("missing helper or return")
    return functions


def instructions(functions, bmi):
    for name, op in (("mask", "shrx"), ("put", "blsi"), ("refill", "blsi")):
        if (op in functions[name]) != bmi:
            raise ValueError(f"unexpected {op} selection for {name}")


def verify(values):
    checks = [PRELUDE]
    for name, value in values.items():
        checks.append("(push 1)")
        if name == "mask":
            checks.append("(assert (and (bvuge s (_ bv12 64)) (bvule s (_ bv27 64))))")
        checks += ["(check-sat)", f"(assert (distinct {value} {CONTRACTS[name]}))",
                   "(check-sat)", "(pop 1)"]
    out = subprocess.run(["z3", "-in"], check=True, timeout=15, text=True,
                         input="\n".join(checks), capture_output=True)
    if out.stdout.split() != ["sat", "unsat"] * len(values):
        raise ValueError(f"equivalence failed for {tuple(values)}: {out.stdout}")


def main(path, variant):
    functions = decode(Path(path).read_text())
    bmi = variant == "combined"
    instructions(functions, bmi)
    verify({name: expression(code) for name, code in functions.items()})
    print(f"shrx={int(bmi)} blsi={int(bmi)} z3={len(functions)}")


if __name__ == "__main__":
    main(*sys.argv[1:])
