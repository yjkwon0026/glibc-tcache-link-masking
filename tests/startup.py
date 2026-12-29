"""Verify startup getrandom requests and cache activation on Linux x86-64."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def check(command, count=None, fault=None):
    env = {} if count is None else {"GLIBC_TUNABLES": f"glibc.malloc.tcache_count={count}"}
    trace = ["strace", "-e", "trace=getrandom", "-e", "raw=getrandom"]
    if fault:
        trace += ["-e", f"inject=getrandom:{fault}"]
    state = "disabled" if count == 0 else "cached"
    result = subprocess.run([*trace, *command, state], env=env, check=True,
                            text=True, capture_output=True, timeout=30)
    calls = re.findall(r"^getrandom\([^,]+, (\w+), (\w+)\)\s+= (.+)$",
                       result.stderr, re.MULTILINE)
    assert len(calls) == result.stderr.count("getrandom(") == 2, result.stderr
    for i, ((size, flags, rc), want) in enumerate(zip(calls, (16, 16)), 1):
        assert int(size, 0) == want and int(flags, 0) == 1, calls
        if fault and fault.endswith((f"when={i}", "when=1+")):
            assert "(INJECTED)" in rc, rc
            if fault.startswith("error="):
                assert rc.startswith("-1 " + fault.split(":")[0][6:]), rc
            else:
                assert int(rc.split()[0], 0) == int(fault.split(":")[0][7:]), rc
        else:
            assert int(rc, 0) == want, rc
    print("PASS", count, fault, state)


def main(build):
    with tempfile.TemporaryDirectory() as directory:
        probe = Path(directory) / "cache-state"
        source = Path(__file__).with_name("cache-state.c")
        subprocess.run(["gcc-15", "-O2", "-fno-builtin", source, "-o", probe], check=True)
        loader = [build / "elf/ld.so", "--inhibit-cache", "--library-path", build]
        deps = subprocess.check_output([*loader, "--list", probe], env={}, text=True)
        assert str(build / "libc.so.6") in deps, deps
        command = [*loader, probe]
        for count in (None, 0, 1, 16, 65535, 65536):
            check(command, count)
        for call in (1, 2):
            for action in ("error=EAGAIN", "error=EPERM", "error=ENOSYS", "retval=0", "retval=1"):
                check(command, fault=f"{action}:when={call}")
        for count in (None, 0):
            check(command, count, "error=EAGAIN:when=1+")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
