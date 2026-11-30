import importlib.util
import os
import sys
import unittest

spec = importlib.util.spec_from_file_location("gate_console", os.path.join(os.path.dirname(os.path.abspath(__file__)), "gate-console.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)


class Gates(unittest.TestCase):
    def test_clean_console_passes(self):
        self.assertEqual(g.gate_console("Server started\nSession running\n")["verdict"], "pass")

    def test_error_line_fails(self):
        r = g.gate_console("ok\nAttempted to call require with invalid argument(s) error at Client.JuiceKit\n")
        self.assertEqual(r["verdict"], "fail")

    def test_repeating_warning_fails_even_with_changing_numbers(self):
        line = "ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type"
        text = "\n".join(f"12:00:0{i} {line}" for i in range(3))
        self.assertEqual(g.gate_console(text)["verdict"], "fail")

    def test_two_repeats_are_tolerated(self):
        self.assertEqual(g.gate_console("warn: x 1\nwarn: x 2\n")["verdict"], "pass")

    def test_perf_thresholds(self):
        self.assertEqual(g.gate_perf({"p95_ms": 19.9, "worst_ms": 33.0})["verdict"], "pass")
        self.assertEqual(g.gate_perf({"p95_ms": 21, "worst_ms": 30})["verdict"], "fail")
        self.assertEqual(g.gate_perf({"p95_ms": 10, "worst_ms": 40})["verdict"], "fail")
        self.assertEqual(g.gate_perf({"frames_ms": [16.0] * 99 + [50.0]})["verdict"], "fail")  # worst frame
        self.assertEqual(g.gate_perf({})["verdict"], "unverified")

    def test_missing_file_is_unverified_not_pass(self):
        sys.argv = ["gate-console.py", "--console", "/nonexistent/console.txt"]
        self.assertEqual(g.main(), 1)


if __name__ == "__main__":
    unittest.main()
