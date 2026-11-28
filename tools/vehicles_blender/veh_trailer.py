"""The parts every articulated trailer shares: a 13.6 m semi-trailer's running gear (three axles of 385/65 R22.5
single tyres at the back, landing legs, the kingpin 1.6 m behind the front), guards, rear end, markers and tape.
A trailer script adds its load body over it."""
from mathutils import Vector
import veh_common as vc
import veh_heavy as vh

L = 13.6
YF = L * 0.5
HALF = 1.275
R = 0.536
KINGPIN = 1.6
DECK = 1.20
AXLES_FROM_REAR = [2.69, 4.0, 5.31]


def running_gear(g, det, body_z=(DECK, 4.0), rail_top=DECK, rear=None, outline=True, guards=True,
                 tape_z=None, front=YF):
    yr = -YF if rear is None else rear
    vh.chassis(g, front - 0.3, yr + 0.15, rail_top - 0.28, rail_top, det)
    g.points["kingpin"] = Vector((0.0, YF - KINGPIN, DECK))
    if det < 2:
        vc.box(g, (-0.08, YF - KINGPIN - 0.08, DECK - 0.08), (0.08, YF - KINGPIN + 0.08, DECK),
               code=vc.CODE_FIXED, col=vc.COL["steel"])
    # Landing legs, wound up.
    yl = YF - 3.0
    for side in (1, -1):
        x = side * 0.95
        vc.box(g, (x - 0.07, yl - 0.07, 0.42), (x + 0.07, yl + 0.07, rail_top - 0.05), code=vc.CODE_FIXED,
               col=vc.COL["chassis"])
        if det < 2:
            vc.box(g, (x - 0.15, yl - 0.15, 0.36), (x + 0.15, yl + 0.15, 0.42), code=vc.CODE_FIXED,
                   col=vc.COL["chassis"])
    if det < 2:
        vc.box(g, (-0.95, yl - 0.03, 0.75), (0.95, yl + 0.03, 0.82), code=vc.CODE_FIXED, col=vc.COL["chassis"])
    axles = [yr + a for a in AXLES_FROM_REAR]
    for y in axles:
        vc.axle_pair(g, HALF - 0.01, y, R, 0.385, det, style="steel", rim_frac=0.58)
    if guards:
        vh.side_guards(g, max(axles) + R + 0.15, yl - 0.35, HALF, det)
    vh.mudflaps(g, min(axles) - R - 0.12, HALF, det, z1=0.85)
    vh.rear_end(g, yr, HALF, det, bar_z=0.52, marker_boards=True, body_z=body_z, outline=outline)
    vh.side_markers(g, front - 0.35, yr + 0.35, rail_top - 0.12, HALF - 0.02, det, step=2.8)
    if tape_z is not None:
        vh.side_tape(g, front - 0.2, yr + 0.2, tape_z, HALF, det)
    return axles
