// Pooled ground-cover cards (scripts/env/systems/hillroad.gd): up to 64 plant kinds packed into a single
// Texture2DArray so an entire strip's low foliage draws in one MultiMesh call. Per-layer dimensions and flags live
// in `card_dims[64]` (width, height, sway, foot_shade) and `card_flags[64]` (thin_near, thin_far, glow, height/width),
// indexed by INSTANCE_CUSTOM.a.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
#define CARD_ARRAY
#define CARD_POOL
#include "res://shaders/env_hillroad_card.gdshaderinc"
