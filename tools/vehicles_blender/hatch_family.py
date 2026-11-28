"""A family hatchback of the 2010s and 2020s: 4.30 m long, 1.80 m wide, 1.46 m tall, 2.64 m between the
axles, 205/55 R16 tyres. Five doors.
blender -b -P hatch_family.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "hatch_family"
META = {"class": "car", "title": "family hatchback", "palette": "car", "share": 0.24,
        "speed_mph": [62, 80], "length_hint": 4.3}
SPEC = veh_car.make_spec(4.30, 0.90, 1.46, 0.88, 2.64, 0.316, nose=0.75, bonnet=0.95, belt=0.96, ws=(1.12, 2.02),
                         roof_end=3.68, tail="hatch")
OPT = veh_car.make_opt(SPEC)


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
