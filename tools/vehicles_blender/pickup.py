"""A double-cab pickup of the 2010s and 2020s: 5.33 m long, 1.86 m wide, 1.81 m tall, 3.10 m between the
axles, 265/65 R17 tyres; the load bed under a hard black cover, a step bumper.
blender -b -P pickup.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "pickup"
META = {"class": "van", "title": "pickup", "palette": "van", "share": 0.20,
        "speed_mph": [60, 78], "length_hint": 5.33}
SPEC = veh_car.make_spec(5.33, 0.93, 1.81, 0.93, 3.10, 0.385, clearance=0.23, nose=0.90, bonnet=1.13, belt=1.16,
                         belt_rise=0.0, ws=(1.30, 2.10), tail="pickup", cab_end=3.40, tumble=0.14,
                         pillars=[(1.48, 2.40), (2.50, 3.22)], shut=[1.75, 2.45, 3.30, 3.42])
SPEC["bed"] = (3.46, 5.30)
OPT = veh_car.make_opt(SPEC, tail={"x": 0.86, "z": 1.0, "w": 0.10, "h": 0.28, "wrap": 0.9}, plate_rear_z=0.62,
                       chmsl_z=1.74, diffuser={"z": 0.55, "w": 1.7, "h": 0.12},
                       grille={"w": 0.9, "h": 0.22, "z": 0.83})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
