"""Check glibc 2.44 key reads and cache activation on Linux x86-64."""
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def check(command, count=None, fault=None):
    env = {} if count is None else {"GLIBC_TUNABLES": f"glibc.malloc.tcache_count={count}"}
    trace = ["strace", "-e", "trace=getrandom", "-e", "raw=getrandom"]
    sizes = [16, 8] if count == 0 else [16, 8, 8, 8]
    if fault:
        call, action, expected = fault
        trace += ["-e", f"inject=getrandom:{action}:when={call}"]
        sizes = sizes[:call]
    state = "disabled" if count == 0 or fault else "cached"
    result = subprocess.run([*trace, *command, state], env=env, check=True,
                            text=True, capture_output=True)
    calls = re.findall(r"^getrandom\([^,]+, (\w+), (\w+)\)\s+= (.+)$",
                       result.stderr, re.MULTILINE)
    assert len(calls) == len(sizes) == result.stderr.count("getrandom("), calls
    for i, ((size, flags, rc), want) in enumerate(zip(calls, sizes), 1):
        assert int(size, 0) == want and int(flags, 0) == 1
        if fault and i == call:
            assert rc.startswith(expected) and "(INJECTED)" in rc
        else:
            assert int(rc, 0) == want
    print("PASS", count, fault, sizes, state)


def main(build):
    with tempfile.TemporaryDirectory() as directory:
        probe = Path(directory) / "cache-state"
        source = Path(__file__).with_name("cache-state.c")
        subprocess.run(["gcc", "-O2", "-fno-builtin", source, "-o", probe], check=True)
        loader = [build / "elf/ld.so", "--inhibit-cache", "--library-path", build]
        deps = subprocess.check_output([*loader, "--list", probe], env={}, text=True)
        assert str(build / "libc.so.6") in deps
        command = [*loader, probe]
        for count in (None, 0, 1, 16, 65535, 65536):
            check(command, count)
        for call in (3, 4):
            for action, expected in (("error=EAGAIN", "-1 EAGAIN"),
                                     ("error=EPERM", "-1 EPERM"), ("retval=1", "0x1 ")):
                check(command, fault=(call, action, expected))


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
