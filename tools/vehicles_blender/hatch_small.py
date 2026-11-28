"""A small hatchback of the 2010s and 2020s: 3.95 m long, 1.74 m wide, 1.48 m tall, 2.50 m between the
axles, 185/65 R15 tyres. Five doors, no rear quarter glass.
blender -b -P hatch_small.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "hatch_small"
META = {"class": "car", "title": "small hatchback", "palette": "car", "share": 0.22,
        "speed_mph": [60, 78], "length_hint": 3.95}
SPEC = veh_car.make_spec(3.95, 0.87, 1.48, 0.78, 2.50, 0.31, nose=0.75, bonnet=0.93, belt=0.95, ws=(0.98, 1.84),
                         roof_end=3.36, tail="hatch", quarter=False)
OPT = veh_car.make_opt(SPEC, head={"w": 0.33}, tail={"w": 0.27})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
