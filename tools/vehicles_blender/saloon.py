"""A saloon of the 2010s and 2020s: 4.75 m long, 1.83 m wide, 1.45 m tall, 2.84 m between the axles, 225/45 R18
tyres. Four doors and a boot.
blender -b -P saloon.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "saloon"
META = {"class": "car", "title": "saloon", "palette": "car", "share": 0.10,
        "speed_mph": [64, 82], "length_hint": 4.75}
SPEC = veh_car.make_spec(4.75, 0.915, 1.45, 0.92, 2.84, 0.33, nose=0.74, bonnet=0.93, belt=0.96, belt_rise=0.07,
                         ws=(1.30, 2.22), roof_end=3.42, boot=4.18, tail="saloon", quarter=False)
OPT = veh_car.make_opt(SPEC, tail={"w": 0.36, "h": 0.10})
OPT["plate_rear_z"] = OPT["tail"]["z"] - 0.03


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
