"""A large panel van of the 2010s and 2020s, long wheelbase, high roof: 5.98 m long, 2.05 m wide, 2.55 m tall,
3.66 m between the axles, 235/65 R16 tyres; glass in the cab doors and the rear doors.
blender -b -P van_large.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "van_large"
META = {"class": "van", "title": "large panel van", "palette": "van", "share": 0.40,
        "speed_mph": [58, 72], "length_hint": 5.98}
SPEC = veh_car.make_spec(5.98, 1.025, 2.55, 0.95, 3.66, 0.355, clearance=0.20, nose=0.84, bonnet=1.14, belt=1.20,
                         belt_rise=0.02, ws=(1.00, 1.78), tail="box", tumble=0.08, crown=0.04, pillars=[],
                         black_b=False, shut=[1.40, 2.25, 3.30, 5.96])
# The windscreen stops at the cab's roof; the high roof rises behind it.
SPEC["top"] = [p for p in SPEC["top"] if p[0] < 1.0] + [(1.0, 1.14), (1.4, 1.62), (1.78, 1.98), (1.95, 2.10),
                                                       (2.35, 2.45), (2.8, 2.51), (5.8, 2.51), (5.94, 2.47),
                                                       (5.98, 2.40)]
SPEC["keys"] = [1.95, 2.35]
OPT = veh_car.make_opt(SPEC, tail={"x": 0.95, "z": 1.05, "w": 0.13, "h": 0.40, "wrap": 0.9}, plate_rear_z=0.60,
                       side_glass=[(1.62, 2.20, 1.25, 1.92)], rear_glass=[(-0.85, -0.12, 1.55, 2.05),
                                                                           (0.12, 0.85, 1.55, 2.05)],
                       handles=[2.1, 3.5], diffuser=None, fog=None, chmsl_z=2.42, mirror_size=(0.24, 0.10, 0.30),
                       mirror_z=1.55)


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
