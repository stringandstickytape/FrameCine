import unittest

import refresh_compare as rc


class ComparisonTest(unittest.TestCase):
    def test_cycles(self):
        self.assertEqual(rc.cadence("24", 72), ({3: 1}, 0))
        self.assertEqual(rc.cadence("30", 120), ({4: 1}, 0))
        self.assertEqual(rc.cadence("60", 120), ({2: 1}, 0))
        self.assertEqual(rc.cadence("25", 72)[0], {2: 3, 3: 22})
        self.assertEqual(rc.cadence("25", 120)[0], {4: 1, 5: 4})
        self.assertEqual(rc.cadence("50", 72)[0], {1: 14, 2: 11})
        self.assertEqual(rc.cadence("50", 120)[0], {2: 3, 3: 2})
        for card, rate in rc.RATES.items():
            for hz in rc.HZ:
                holds, rms = rc.cadence(card, hz)
                self.assertEqual(sum(n * count for n, count in holds.items()) * rate,
                                 sum(holds.values()) * hz)
                if rate.denominator > 1:
                    self.assertGreater(rms, 0)

    def test_draws(self):
        ticks = [(0, 0), (1000, 1), (21000, 1), (41000, 2), (81000, 4), (82000, 4)]
        result = rc.draws(ticks, "25")
        self.assertEqual(result["skipped"], 1)
        self.assertEqual(result["rms"], 0)
        self.assertEqual(result["p95"], 40)
        with self.assertRaises(ValueError):
            rc.draws(ticks[::-1], "25")

    def test_presents_are_independent(self):
        row = {"prior": {"us": 1000, "frame_presents": 100, "frame_submits": 70, "dropped_frames": 11,
                         "reprojected_frames": 50},
               "after": {"us": 2001000, "frame_presents": 340, "frame_submits": 190, "dropped_frames": 12,
                         "reprojected_frames": 170}}
        self.assertEqual(rc.compositor(row), {"hz": 120, "drops": 1, "reprojection": 50,
                                              "submits": 120, "total": 240})
        row["after"]["frame_presents"] = 5
        self.assertIsNone(rc.compositor(row))
        self.assertIsNone(rc.compositor({"prior": {}, "after": {}}))

    def test_no_charging_estimates(self):
        samples = [{"status": "Discharging", "power_w": p} for p in (7.0, 9.0)]
        self.assertEqual(rc.power(samples), 8.0)
        for bad in [{}, {"status": "Charging", "power_w": 3}, {"status": "Discharging"}]:
            self.assertIsNone(rc.power(samples + [bad]))
        self.assertIsNone(rc.power([]))

    def test_coverage_and_power(self):
        rows = [{"card": c, "hz": hz, "ticks": [[0, 0], [20000, 1], [40000, 2]],
                 "prior": {"us": 0, "frame_presents": 0}, "after": {"us": 1000000, "frame_presents": hz},
                 "battery": [{"status": "Discharging", "power_w": hz / 10}] * 2}
                for c in rc.RATES for hz in rc.HZ]
        data = {"desktop": False, "date_utc": "test", "room": "void", "seconds": 5,
                "complete": True, "rows": rows, "switches": []}
        self.assertIn("+4.80 W", rc.render(data))
        data["desktop"] = True
        self.assertNotIn("+4.80 W", rc.render(data))
        data["rows"].pop()
        self.assertIn("Incomplete run", rc.render(data))


if __name__ == "__main__":
    unittest.main()
