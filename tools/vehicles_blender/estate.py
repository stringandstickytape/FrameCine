"""An estate car of the 2010s and 2020s: 4.70 m long, 1.83 m wide, 1.49 m tall, 2.80 m between the axles,
225/50 R17 tyres, roof rails and a tow bar (it pulls the caravan: its tow ball is a named point).
blender -b -P estate.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "estate"
META = {"class": "car", "title": "estate", "palette": "car", "share": 0.12,
        "speed_mph": [62, 80], "length_hint": 4.7}
SPEC = veh_car.make_spec(4.70, 0.915, 1.49, 0.92, 2.80, 0.33, nose=0.74, bonnet=0.93, belt=0.96, belt_rise=0.05,
                         ws=(1.28, 2.18), tail="estate")
OPT = veh_car.make_opt(SPEC, roof_rails=(2.3, 4.35), towbar={"z": 0.40}, tail={"z": 0.98, "w": 0.24, "h": 0.16})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
