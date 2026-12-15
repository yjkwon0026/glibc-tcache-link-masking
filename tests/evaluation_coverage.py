"""Line coverage for the evaluation modules using CPython 3.14 monitoring."""
from pathlib import Path
import sys
import trace
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
MODULES = ('security/information.py', 'security/dispersion.py', 'benchmarks/applications.py',
           'benchmarks/app_share.py', 'benchmarks/factorial.py', 'tests/compiler_check.py')


def run():
    hits = {str(ROOT / f): set() for f in MODULES}
    monitor = sys.monitoring
    tool = monitor.COVERAGE_ID

    def line(code, lineno):
        if code.co_filename in hits:
            hits[code.co_filename].add(lineno)
        return monitor.DISABLE

    monitor.use_tool_id(tool, 'evaluation lines')
    try:
        monitor.register_callback(tool, monitor.events.LINE, line)
        monitor.set_events(tool, monitor.events.LINE)
        suite = unittest.defaultTestLoader.discover(str(ROOT / 'tests'))
        suite.addTests(unittest.defaultTestLoader.discover(str(ROOT / 'tests'),
                                                           pattern='compiler_test.py'))
        result = unittest.TextTestRunner().run(suite)
    finally:
        monitor.set_events(tool, 0)
        monitor.free_tool_id(tool)
    failed = not result.wasSuccessful() or bool(result.skipped)
    for name, executed in hits.items():
        lines = set(trace._find_executable_linenos(name))
        count = len(lines & executed)
        print(f'{Path(name).relative_to(ROOT)} {count}/{len(lines)} {count/len(lines):.1%}')
        failed |= count/len(lines) < .8
    return int(failed)


if __name__ == '__main__':
    sys.exit(run())
