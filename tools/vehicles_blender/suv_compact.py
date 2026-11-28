"""A compact SUV of the 2010s and 2020s: 4.40 m long, 1.84 m wide, 1.62 m tall, 2.66 m between the axles,
215/60 R17 tyres, black cladding round the arches and sills, roof rails.
blender -b -P suv_compact.py -- <output folder>"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import veh_common as vc  # noqa: E402
import veh_car  # noqa: E402

ID = "suv_compact"
META = {"class": "car", "title": "compact SUV", "palette": "car", "share": 0.18,
        "speed_mph": [62, 78], "length_hint": 4.4}
SPEC = veh_car.make_spec(4.40, 0.92, 1.62, 0.90, 2.66, 0.345, clearance=0.19, nose=0.83, bonnet=1.04, belt=1.07,
                         belt_rise=0.05, ws=(1.14, 1.98), roof_end=3.86, tail="hatch", cladding=True)
OPT = veh_car.make_opt(SPEC, roof_rails=(2.0, 3.85), head={"h": 0.09})


def build(det):
    return veh_car.build(SPEC, OPT, det)


if __name__ == "__main__":
    vc.main(ID, build, META)
