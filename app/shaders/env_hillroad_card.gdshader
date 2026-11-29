// A ground-cover card or a tree's (scripts/env/systems/hillroad.gd): one picture of a plant, cut out by its alpha, lit by the
// sun and sky as the land is, into haze with distance. Near the eye it is two crossed quads; from lod_near to
// lod_far the second quad narrows to nothing and the first turns about the plant's own up to face the eye, so
// beyond lod_far each plant is one quad (the owner's idea, 2026-11-29). The eye is the middle of the two eyes, so
// both see the same card.
// UV: x across the card, y 1 at the plant's foot. UV2.x: 0 the first quad, 1 the second.
// INSTANCE_CUSTOM: r a random seed, g a brightness offset.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
#include "res://shaders/env_hillroad_card.gdshaderinc"
