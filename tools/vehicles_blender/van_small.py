"""A small panel van of the 2010s and 2020s: 4.45 m long, 1.85 m wide, 1.84 m tall, 2.78 m between the axles,
205/60 R16 tyres; glass only in the cab doors, two rear doors with tall lamps on the corners.
blender -b -P van_small.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "van_small"
META = {"class": "van", "title": "small van", "palette": "van", "share": 0.40,
        "speed_mph": [60, 76], "length_hint": 4.45}
SPEC = veh_car.make_spec(4.45, 0.925, 1.84, 0.86, 2.78, 0.325, nose=0.80, bonnet=1.02, belt=1.04, belt_rise=0.02,
                         ws=(1.05, 1.86), tail="box", tumble=0.09, crown=0.03, pillars=[], black_b=False,
                         shut=[1.28, 2.18, 2.95, 4.43])
OPT = veh_car.make_opt(SPEC, tail={"x": 0.83, "z": 1.0, "w": 0.13, "h": 0.32, "wrap": 0.9}, plate_rear_z=0.62,
                       side_glass=[(1.43, 2.12, 1.08, 1.60)], handles=[2.0], diffuser=None, fog=None)


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
