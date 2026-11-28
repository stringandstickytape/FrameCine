extends RefCounted

## The planting plan drawn as plain shapes until the flora library draws it (docs/environments/roadway.md): one
## obvious stand-in per kind, grey-green, so the pictures have mass in the right places. Nothing here pretends to be
## a plant. The lead binds roadway/planting_plan.gd's plan to the flora library instead of this file.
##
##   static draw(plan, kit)      every item of the plan into a MeshKit (the structure shader draws it, one draw)

const MeshKit := preload("res://scripts/env/systems/roadway/mesh_kit.gd")

## Per kind: the shape (box, cone, tree: a trunk and a cone) and its colour.
const LOOK := {
	"verge_grass": ["box", Color(0.36, 0.42, 0.26)],
	"tall_herb": ["box", Color(0.44, 0.47, 0.30)],
	"flowers": ["box", Color(0.55, 0.52, 0.34)],
	"hedge": ["box", Color(0.26, 0.33, 0.20)],
	"scrub": ["cone", Color(0.30, 0.37, 0.22)],
	"tree": ["tree", Color(0.29, 0.36, 0.22)],
	"wood": ["tree", Color(0.25, 0.32, 0.20)],
	"reserve_shrub": ["box", Color(0.30, 0.36, 0.22)],
}


static func draw(plan: Dictionary, kit: MeshKit) -> void:
	kit.kind = MeshKit.KIND_GRASS
	kit.gloss = 0.0
	for kind: String in plan:
		var look: Array = LOOK.get(kind, ["box", Color(0.4, 0.45, 0.3)])
		var xfs: Array = plan[kind]["xf"]
		var custom: PackedColorArray = plan[kind]["custom"]
		for i in xfs.size():
			var xf: Transform3D = xfs[i]
			var c: Color = look[1]
			var v := 0.85 + 0.3 * custom[i].r
			kit.color = Color(c.r * v, c.g * v, c.b * v)
			match str(look[0]):
				"box":
					var size := xf.basis.get_scale()
					var b := xf.basis.orthonormalized()
					kit.box(Transform3D(b, xf.origin + Vector3(0.0, size.y * 0.5, 0.0)), size)
				"cone":
					var size := xf.basis.get_scale()
					kit.cyl(Transform3D(xf.basis.orthonormalized(), xf.origin), size.x * 0.5, 0.0, size.y, 5, false)
				"tree":
					var size := xf.basis.get_scale()
					var b := xf.basis.orthonormalized()
					if custom[i].b >= 0.999 and kind == "wood":
						# A whole wood block, far off: a box the size of the block.
						kit.box(Transform3D(b, xf.origin + Vector3(0.0, size.y * 0.5, 0.0)), size)
						continue
					kit.color = Color(0.30, 0.26, 0.20)
					kit.cyl(Transform3D(b, xf.origin), size.y * 0.03, size.y * 0.025, size.y * 0.35, 4, false)
					kit.color = Color(c.r * v, c.g * v, c.b * v)
					kit.cyl(Transform3D(b, xf.origin + Vector3(0.0, size.y * 0.25, 0.0)), size.x * 0.5, 0.0,
							size.y * 0.75, 6, false)
