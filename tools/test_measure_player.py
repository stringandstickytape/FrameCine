from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from measure_player import review, warm


class Measurements(unittest.TestCase):
    def test_flags(self):
        sample = dict(case="void_start", static_mib=240, p99_ms=15, dropped=0, worst_ms=16)
        result = dict(first_draw_ms=900, seek_ms=[42, 45], retry_ms=60, samples=[sample])
        self.assertEqual(review(result), [])
        result.update(first_draw_ms=1200, seek_ms=[42, 300], retry_ms=1200)
        result["samples"].append(dict(sample, case="void", static_mib=260, p99_ms=28, dropped=5, worst_ms=250))
        self.assertEqual(len(review(result)), 7)

    def test_reuse_excludes_pc_credentials_and_settings(self):
        with TemporaryDirectory() as tmp:
            src, out = Path(tmp, "src"), Path(tmp, "out")
            profile = Path("godot/app_userdata/FrameCine")
            for name in ("shader_cache/fixture", "pc_windows_test/token", "settings.cfg"):
                path = src / profile / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"fixture")
            warm(src, out)
            self.assertEqual([p.name for p in (out / profile).iterdir()], ["shader_cache"])


if __name__ == "__main__":
    unittest.main()
