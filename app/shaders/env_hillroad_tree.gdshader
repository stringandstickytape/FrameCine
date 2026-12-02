// A tree as a card (scripts/env/systems/hillroad.gd): as env_hillroad_card.gdshader, its picture one layer of an
// array of every kind of tree, so a wood of many kinds is one draw. The card is a metre square; a tree's size is
// its instance's scale. INSTANCE_CUSTOM.b: glow (>0) or solid/no-sway (<0). INSTANCE_CUSTOM.a: the layer.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
#define CARD_ARRAY
#include "res://shaders/env_hillroad_card.gdshaderinc"
