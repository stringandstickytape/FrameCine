"""A people carrier of the 2010s and 2020s: 4.55 m long, 1.82 m wide, 1.68 m tall, 2.80 m between the axles,
215/60 R16 tyres, a long steep windscreen, seven seats' worth of glass, an upright tail.
blender -b -P mpv.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "mpv"
META = {"class": "car", "title": "people carrier", "palette": "car", "share": 0.07,
        "speed_mph": [60, 76], "length_hint": 4.55}
SPEC = veh_car.make_spec(4.55, 0.91, 1.68, 0.90, 2.80, 0.325, nose=0.78, bonnet=0.97, belt=0.99, belt_rise=0.03,
                         ws=(0.95, 1.95), tail="estate", tumble=0.14)
OPT = veh_car.make_opt(SPEC, tail={"z": 1.02, "w": 0.22, "h": 0.22})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
