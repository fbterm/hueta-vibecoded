class_name CSCharacterModel
## Smooth procedural soldier built from lofted (ring-by-ring) meshes.

static func _m(c: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	return m

## rings: [y, half_width, half_depth, z_offset], bottom to top. sq < 1 gives a boxier section.
static func loft(parent: Node3D, rings: Array, material: Material, pos := Vector3.ZERO, sq := 1.0, seg := 20) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var all: Array = [[rings[0][0], 0.0, 0.0, rings[0][3]]] + rings + [[rings[-1][0], 0.0, 0.0, rings[-1][3]]]
	for r in all:
		for i in seg:
			var a := TAU * i / seg
			var cx := signf(cos(a)) * pow(absf(cos(a)), sq)
			var cz := signf(sin(a)) * pow(absf(sin(a)), sq)
			st.add_vertex(Vector3(cx * r[1], r[0], cz * r[2] + r[3]))
	for j in all.size() - 1:
		for i in seg:
			var a0 := j * seg + i
			var a1 := j * seg + (i + 1) % seg
			for k in [a0, a1, a0 + seg, a1, a1 + seg, a0 + seg]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi

## Tapered, rounded limb segment from a to b.
static func limb(parent: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, material: Material) -> void:
	var l := a.distance_to(b)
	var mi := loft(parent, [[-ra * 0.7, ra * 0.7, ra * 0.7, 0.0], [0.0, ra, ra, 0.0], [l * 0.3, ra * 1.06, ra * 1.06, 0.0],
		[l, rb, rb, 0.0], [l + rb * 0.7, rb * 0.7, rb * 0.7, 0.0]], material)
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), a)

static func build(actor: CSActor) -> void:
	var ct := actor.team == 0
	var uniform := _m(Color(0.16, 0.23, 0.36) if ct else Color(0.50, 0.39, 0.25))
	var pants := _m(Color(0.12, 0.16, 0.24) if ct else Color(0.27, 0.27, 0.19))
	var vest := _m(Color(0.07, 0.09, 0.12) if ct else Color(0.23, 0.17, 0.10), 0.72)
	var gear := _m(Color(0.035, 0.04, 0.05), 0.65)
	var skin := _m(Color(0.72, 0.51, 0.38), 0.6)
	var accent := _m(Color(0.25, 0.55, 0.95) if ct else Color(0.90, 0.42, 0.12), 0.6)
	var lens := _m(Color(0.08, 0.16, 0.22), 0.08, 0.8)
	var v := actor._visual

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.115 * side, 0.94, 0)
		v.add_child(leg)
		loft(leg, [[-0.46, .074, .078, 0], [-0.30, .088, .096, 0], [-0.10, .108, .115, 0], [0.03, .095, .11, 0]], pants)
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0, -0.44, 0)
		leg.add_child(knee)
		loft(knee, [[-0.40, .062, .068, 0], [-0.22, .082, .092, .012], [-0.04, .074, .080, 0], [0.05, .060, .065, 0]], pants)
		loft(knee, [[-0.09, .045, .022, -.07], [-0.02, .066, .038, -.072], [0.06, .045, .022, -.064]], gear, Vector3.ZERO, 0.7)
		loft(knee, [[-0.50, .083, .155, -.045], [-0.455, .086, .158, -.045], [-0.41, .080, .12, -.02], [-0.36, .074, .086, 0], [-0.27, .072, .080, 0]], gear, Vector3.ZERO, 0.8)
		if side < 0.0:
			actor._leg_l = leg
		else:
			actor._leg_r = leg
	loft(v, [[0.84, .09, .08, 0], [0.90, .18, .125, 0], [1.02, .17, .115, 0]], pants)
	loft(v, [[0.975, .178, .125, 0], [1.035, .176, .123, 0]], gear)

	actor._upper = Node3D.new()
	actor._upper.position = Vector3(0, 1.0, 0)
	v.add_child(actor._upper)
	var u := actor._upper
	loft(u, [[-0.02, .165, .112, 0], [0.12, .158, .108, 0], [0.28, .208, .132, 0], [0.40, .235, .128, 0], [0.47, .19, .105, 0], [0.53, .07, .07, 0]], uniform, Vector3.ZERO, 0.85, 28)
	loft(u, [[0.06, .178, .135, -.004], [0.10, .184, .142, -.006], [0.30, .208, .162, -.008], [0.42, .185, .148, 0], [0.46, .13, .11, 0]], vest, Vector3.ZERO, 0.65, 28)
	for i in 3:
		loft(u, [[0.085, .040, .026, 0], [0.10, .046, .034, 0], [0.19, .046, .034, 0], [0.205, .040, .026, 0]], gear, Vector3((i - 1) * 0.103, 0, -0.152), 0.5)
	loft(u, [[0.10, .13, .05, 0], [0.14, .15, .07, 0], [0.38, .14, .065, 0], [0.43, .09, .04, 0]], gear, Vector3(0, 0, 0.17), 0.6)  # backpack
	loft(u, [[0.335, .045, .008, 0], [0.375, .045, .008, 0]], accent, Vector3(0, 0, -0.167), 0.4)
	for side in [-1.0, 1.0]:
		loft(u, [[0.33, .075, .085, 0], [0.42, .095, .10, 0], [0.495, .06, .07, 0]], uniform, Vector3(0.215 * side, 0, 0))

	loft(u, [[0.49, .062, .062, 0], [0.62, .056, .058, 0]], skin if ct else gear)
	var head := skin if ct else gear
	loft(u, [[0.570, .045, .055, -.022], [0.605, .082, .092, -.014], [0.665, .102, .112, -.004], [0.730, .108, .118, .004], [0.790, .094, .108, .008], [0.830, .055, .068, .008]], head, Vector3.ZERO, 0.95, 28)
	if ct:
		loft(u, [[0.625, .016, .014, 0], [0.650, .022, .026, -.004], [0.690, .010, .012, .006]], skin, Vector3(0, 0, -0.110))  # nose
		loft(u, [[0.728, .132, .146, .010], [0.760, .134, .150, .008], [0.810, .118, .132, .010], [0.848, .078, .090, .010], [0.866, .030, .036, .010]], vest, Vector3.ZERO, 1.0, 28)
		loft(u, [[0.676, .070, .012, 0], [0.692, .092, .022, 0], [0.718, .092, .022, 0], [0.730, .070, .012, 0]], lens, Vector3(0, 0, -0.108), 0.6)
		for side in [-1.0, 1.0]:
			loft(u, [[0.65, .018, .030, 0], [0.69, .030, .046, 0], [0.735, .018, .030, 0]], gear, Vector3(0.112 * side, 0, 0.01))
	else:
		loft(u, [[0.680, .066, .008, 0], [0.697, .078, .014, 0], [0.716, .062, .008, 0]], skin, Vector3(0, 0, -0.108), 0.8)
		for side in [-1.0, 1.0]:
			CSWeapons.sphere(u, 0.011, Vector3(0.033 * side, 0.698, -0.122), gear)
		loft(u, [[0.738, .116, .128, .004], [0.775, .112, .125, .006], [0.815, .088, .102, .008], [0.845, .040, .050, .008]], accent)  # bandana
		loft(u, [[0.515, .085, .085, 0], [0.560, .098, .10, -.006], [0.600, .072, .075, 0]], vest)  # scarf

	var rifle := not (actor.current in ["usp", "glock", "deagle", "knife"])
	var gun_pos := Vector3(0.10, 0.27, -0.34) if rifle else Vector3(0.08, 0.32, -0.46)
	actor._gun_holder = Node3D.new()
	actor._gun_holder.position = gun_pos
	u.add_child(actor._gun_holder)
	var hands := [gun_pos + Vector3(0.015, -0.09, 0.09), gun_pos + (Vector3(-0.04, -0.03, -0.25) if rifle else Vector3(-0.04, -0.08, 0.08))]
	var elbows := [Vector3(0.31, 0.19, -0.05), Vector3(-0.24, 0.17, -0.20)]
	for i in 2:
		var sh := Vector3(0.235 if i == 0 else -0.235, 0.42, 0)
		var el: Vector3 = elbows[i]
		var ha: Vector3 = hands[i]
		limb(u, sh, el, 0.072, 0.054, uniform)
		limb(u, el, ha, 0.056, 0.038, uniform)
		limb(u, sh.lerp(el, 0.45), sh.lerp(el, 0.62), 0.077, 0.073, accent)  # armband
		limb(u, el.lerp(ha, 0.82), ha, 0.047, 0.044, gear)  # glove
	for pivot in [v, u, actor._leg_l, actor._leg_r, actor._leg_l.get_node("Knee"), actor._leg_r.get_node("Knee")]:
		CSMeshMerge.merge(pivot)
