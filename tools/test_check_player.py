import unittest
from check_player import verdict


class CheckPlayer(unittest.TestCase):
    success = "UI input test: 320 checks, all passed\n"

    def test_false_success(self):
        for issue in ("SCRIPT ERROR: bad", "Parse Error: invalid", "FAIL click", "SKIP no media",
                      "ERROR: Failed to load script", "ERROR: 3 resources still in use at exit"):
            with self.subTest(issue=issue):
                self.assertTrue(verdict("ui", 0, issue + "\n" + self.success))
                self.assertTrue(verdict("ui", 0, self.success + issue))

    def test_missing_wrong_or_empty_summary(self):
        for line in ("", "PASS test", "UI input test: 0 checks, all passed", "Pane test: 10 checks, all passed"):
            self.assertTrue(verdict("ui", 0, line))

    def test_process(self):
        self.assertTrue(verdict("ui", None, self.success))
        self.assertTrue(verdict("ui", 1, self.success))
        self.assertFalse(verdict("ui", 0, self.success))
        self.assertFalse(verdict("switches", 0, "test_switches: 300 passed, 0 failed\r\n"))


if __name__ == "__main__":
    unittest.main()
