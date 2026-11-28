"""A large SUV of the 2010s and 2020s: 4.90 m long, 1.96 m wide, 1.76 m tall, 2.95 m between the axles,
255/55 R19 tyres, an upright tail, cladding, roof rails, a tow bar.
blender -b -P suv_large.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "suv_large"
META = {"class": "car", "title": "large SUV", "palette": "car", "share": 0.07,
        "speed_mph": [64, 82], "length_hint": 4.9}
SPEC = veh_car.make_spec(4.90, 0.98, 1.76, 0.95, 2.95, 0.38, clearance=0.21, nose=0.90, bonnet=1.12, belt=1.15,
                         belt_rise=0.04, ws=(1.30, 2.12), tail="estate", cladding=True, tumble=0.17)
OPT = veh_car.make_opt(SPEC, roof_rails=(2.2, 4.6), towbar={"z": 0.45}, head={"w": 0.40, "h": 0.09},
                       grille={"w": 0.85, "h": 0.2, "z": 0.80}, tail={"z": 1.12, "w": 0.30, "h": 0.12})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
