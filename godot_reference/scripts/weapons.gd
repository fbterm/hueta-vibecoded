class_name CSWeapons
extends RefCounted
## Weapon stats + procedural models (first-person viewmodels and world guns for bots).

const WEAPONS := {
	"knife": {
		"name": "Knife", "parody": "The classic last resort", "price": 0, "slot": 3,
		"damage": 55, "head_mult": 1.5, "caps": 0.0, "rpm": 125, "mag": 0, "reserve": 0,
		"reload": 0.0, "spread": 0.0, "move_spread": 0.0, "recoil": 0.0,
		"auto": false, "range": 2.5, "sound": "shoot_knife", "scope": false, "color": Color(0.75, 0.78, 0.82)
	},
	"usp": {
		"name": "USP-S", "parody": "Quietly judgmental", "price": 200, "slot": 2,
		"damage": 30, "head_mult": 3.5, "caps": 0.15, "rpm": 350, "mag": 12, "reserve": 48,
		"reload": 1.8, "spread": 0.007, "move_spread": 0.022, "recoil": 0.35,
		"auto": false, "range": 70, "sound": "shoot_pistol", "scope": false, "color": Color(0.22, 0.24, 0.27)
	},
	"glock": {
		"name": "Glock-18", "parody": "T-side starter pistol", "price": 400, "slot": 2,
		"damage": 26, "head_mult": 3.0, "caps": 0.1, "rpm": 420, "mag": 20, "reserve": 60,
		"reload": 1.9, "spread": 0.012, "move_spread": 0.028, "recoil": 0.38,
		"auto": false, "range": 60, "sound": "shoot_pistol", "scope": false, "color": Color(0.18, 0.19, 0.21)
	},
	"deagle": {
		"name": "Desert Eagle", "parody": "Hand cannon, zero chill", "price": 700, "slot": 2,
		"damage": 58, "head_mult": 2.7, "caps": 0.35, "rpm": 220, "mag": 7, "reserve": 35,
		"reload": 2.1, "spread": 0.009, "move_spread": 0.045, "recoil": 1.25,
		"auto": false, "range": 95, "sound": "shoot_deagle", "scope": false, "color": Color(0.68, 0.64, 0.55)
	},
	"mp9": {
		"name": "MP9", "parody": "Spray and pray", "price": 1250, "slot": 1,
		"damage": 24, "head_mult": 3.0, "caps": 0.2, "rpm": 850, "mag": 30, "reserve": 120,
		"reload": 2.0, "spread": 0.02, "move_spread": 0.032, "recoil": 0.28,
		"auto": true, "range": 60, "sound": "shoot_smg", "scope": false, "color": Color(0.3, 0.32, 0.34)
	},
	"ak47": {
		"name": "AK-47", "parody": "One tap, no regrets", "price": 2700, "slot": 1,
		"damage": 36, "head_mult": 4.0, "caps": 0.45, "rpm": 600, "mag": 30, "reserve": 90,
		"reload": 2.4, "spread": 0.011, "move_spread": 0.036, "recoil": 0.55,
		"auto": true, "range": 100, "sound": "shoot_ak", "scope": false, "color": Color(0.52, 0.29, 0.14)
	},
	"m4": {
		"name": "M4A1-S", "parody": "CT insurance policy", "price": 3100, "slot": 1,
		"damage": 33, "head_mult": 4.0, "caps": 0.45, "rpm": 650, "mag": 25, "reserve": 75,
		"reload": 2.2, "spread": 0.008, "move_spread": 0.028, "recoil": 0.42,
		"auto": true, "range": 100, "sound": "shoot_m4", "scope": false, "color": Color(0.25, 0.28, 0.32)
	},
	"awp": {
		"name": "AWP", "parody": "Scope, click, disconnect", "price": 4750, "slot": 1,
		"damage": 120, "head_mult": 2.0, "caps": 0.9, "rpm": 45, "mag": 5, "reserve": 30,
		"reload": 3.2, "spread": 0.035, "move_spread": 0.07, "recoil": 2.2,
		"auto": false, "range": 130, "sound": "shoot_awp", "scope": true, "color": Color(0.18, 0.32, 0.22)
	},
}

const BUY_ORDER := ["usp", "glock", "deagle", "mp9", "ak47", "m4", "awp"]
const BUY_HOTKEYS := {
	"1": "usp", "2": "glock", "3": "deagle", "4": "mp9",
	"5": "ak47", "6": "m4", "7": "awp", "8": "kevlar", "9": "helmet", "0": "grenade"
}

# Viewmodel rest transforms (camera space) per weapon.
const VM_REST := {
	"knife": [Vector3(0.30, -0.18, -0.52), Vector3(84.0, 0.0, -18.0)],
	"usp": [Vector3(0.22, -0.21, -0.44), Vector3(0.0, 2.0, 0.0)],
	"glock": [Vector3(0.22, -0.21, -0.44), Vector3(0.0, 2.0, 0.0)],
	"deagle": [Vector3(0.24, -0.23, -0.46), Vector3(0.0, 2.0, 0.0)],
	"mp9": [Vector3(0.24, -0.24, -0.44), Vector3(0.0, 2.0, 0.0)],
	"ak47": [Vector3(0.23, -0.23, -0.40), Vector3(0.0, 2.0, 0.0)],
	"m4": [Vector3(0.23, -0.23, -0.40), Vector3(0.0, 2.0, 0.0)],
	"awp": [Vector3(0.24, -0.24, -0.40), Vector3(0.0, 2.0, 0.0)],
}

const MUZZLE_Z := {
	"knife": -0.25, "usp": -0.38, "glock": -0.21, "deagle": -0.23,
	"mp9": -0.34, "ak47": -0.70, "m4": -0.73, "awp": -0.91,
}

static func get_def(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["knife"])

# ---------- Materials ----------

static func mat(color: Color, metallic: float = 0.3, roughness: float = 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

static func glow_mat(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

static func _mats() -> Dictionary:
	return {
		"steel": mat(Color(0.30, 0.32, 0.35), 0.85, 0.32),
		"steel_light": mat(Color(0.62, 0.65, 0.69), 0.9, 0.24),
		"dark": mat(Color(0.075, 0.085, 0.10), 0.55, 0.46),
		"polymer": mat(Color(0.05, 0.055, 0.065), 0.1, 0.72),
		"rubber": mat(Color(0.035, 0.037, 0.042), 0.0, 0.95),
		"wood": mat(Color(0.42, 0.21, 0.08), 0.05, 0.58),
		"wood_dark": mat(Color(0.28, 0.14, 0.055), 0.05, 0.62),
		"olive": mat(Color(0.23, 0.30, 0.19), 0.15, 0.66),
		"olive_dark": mat(Color(0.15, 0.20, 0.13), 0.2, 0.62),
		"tan": mat(Color(0.55, 0.45, 0.31), 0.1, 0.72),
		"gold": mat(Color(0.72, 0.55, 0.25), 0.85, 0.3),
		"glass": glow_mat(Color(0.35, 0.72, 0.95), 0.8),
		"sight_red": glow_mat(Color(1.0, 0.15, 0.1), 3.0),
		"glove": mat(Color(0.055, 0.062, 0.075), 0.05, 0.85),
		"glove_pad": mat(Color(0.12, 0.13, 0.15), 0.1, 0.75),
		"sleeve": mat(Color(0.10, 0.14, 0.22), 0.0, 0.9),
		"sleeve_t": mat(Color(0.30, 0.25, 0.17), 0.0, 0.9),
	}

# ---------- Primitive helpers ----------

static var _box_cache: Dictionary = {}

## Box with chamfered edges; blended normals make the edges catch light.
static func _bevel_mesh(size: Vector3) -> ArrayMesh:
	if _box_cache.has(size):
		return _box_cache[size]
	var h := size * 0.5
	var r := minf(minf(size.x, size.y), size.z) * 0.28
	r = minf(r, 0.014)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# vertex of a corner lying on the face that looks along the given axis
	var v := func(c: Vector3, axis: int) -> Array:
		var p := c * (h - Vector3.ONE * r)
		p[axis] = c[axis] * h[axis]
		var n := Vector3.ZERO
		n[axis] = c[axis]
		return [p, n]
	var tri := func(a: Array, b: Array, c: Array) -> void:
		if (b[0] - a[0]).cross(c[0] - a[0]).dot(a[0] + b[0] + c[0]) > 0.0:
			var t := b
			b = c
			c = t
		for q in [a, b, c]:
			st.set_normal(q[1])
			st.set_uv(Vector2(q[0].x + q[0].z, q[0].y + q[0].z))
			st.add_vertex(q[0])
	var quad := func(a: Array, b: Array, c: Array, d: Array) -> void:
		tri.call(a, b, c)
		tri.call(a, c, d)
	for axis in 3:
		var i := (axis + 1) % 3
		var j := (axis + 2) % 3
		for s in [-1.0, 1.0]:
			var f: Array = []
			for uv in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var c := Vector3.ZERO
				c[axis] = s
				c[i] = uv[0]
				c[j] = uv[1]
				f.append(v.call(c, axis))
			quad.call(f[0], f[1], f[2], f[3])
		# four edges running along this axis
		for si in [-1.0, 1.0]:
			for sj in [-1.0, 1.0]:
				var c0 := Vector3.ZERO
				c0[axis] = -1.0
				c0[i] = si
				c0[j] = sj
				var c1 := c0
				c1[axis] = 1.0
				quad.call(v.call(c0, i), v.call(c1, i), v.call(c1, j), v.call(c0, j))
	for k in 8:
		var c := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		tri.call(v.call(c, 0), v.call(c, 1), v.call(c, 2))
	var mesh := st.commit()
	_box_cache[size] = mesh
	return mesh

static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _bevel_mesh(size)
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material, rot: Vector3 = Vector3.ZERO, segments: int = 32) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi

static func capsule_between(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	var seg_len := a.distance_to(b)
	mesh.radius = radius
	mesh.height = maxf(seg_len, radius * 2.02)
	mesh.radial_segments = 28
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = material
	var dir := (b - a).normalized()
	if dir.length_squared() > 0.001:
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (a + b) * 0.5)
	else:
		mi.position = a
	parent.add_child(mi)
	return mi

static func capsule(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	mesh.rings = 12
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# ---------- Gun models (local origin near the receiver, muzzle points to -Z) ----------

static func _build_gun_model(root: Node3D, id: String) -> void:
	var m := _mats()
	match id:
		"knife":
			box(root, Vector3(0.036, 0.048, 0.16), Vector3(0, -0.055, 0.07), m["rubber"], Vector3(-0.12, 0, 0))
			for i in range(4):
				box(root, Vector3(0.040, 0.050, 0.012), Vector3(0, -0.064 - i * 0.006, 0.015 + i * 0.035), m["dark"], Vector3(-0.12, 0, 0))
			box(root, Vector3(0.11, 0.02, 0.03), Vector3(0, -0.03, -0.015), m["steel"], Vector3(-0.12, 0, 0))
			box(root, Vector3(0.014, 0.052, 0.25), Vector3(0, -0.012, -0.155), m["steel_light"], Vector3(-0.06, 0, 0))
			box(root, Vector3(0.010, 0.018, 0.25), Vector3(0.004, 0.006, -0.155), m["steel"], Vector3(-0.06, 0, 0))
			box(root, Vector3(0.014, 0.036, 0.07), Vector3(0, 0.002, -0.305), m["steel_light"], Vector3(-0.25, 0, 0))
		"usp":
			_build_pistol(root, m, 1.0, m["dark"], true, false)
		"glock":
			_build_pistol(root, m, 1.02, m["dark"], false, true)
		"deagle":
			_build_pistol(root, m, 1.28, m["steel_light"], false, false)
			box(root, Vector3(0.030, 0.018, 0.20), Vector3(0, 0.074, -0.08), m["steel_light"])
			box(root, Vector3(0.05, 0.016, 0.06), Vector3(0, 0.064, -0.175), m["gold"])
		"mp9":
			box(root, Vector3(0.062, 0.085, 0.32), Vector3(0, 0, -0.06), m["polymer"])
			box(root, Vector3(0.05, 0.022, 0.28), Vector3(0, 0.052, -0.07), m["steel"])
			box(root, Vector3(0.066, 0.03, 0.10), Vector3(0, 0.003, -0.20), m["dark"])
			cyl(root, 0.014, 0.10, Vector3(0, 0.016, -0.27), m["steel"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.021, 0.04, Vector3(0, 0.016, -0.325), m["dark"], Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.035, 0.07, 0.19), Vector3(0.054, 0.012, 0.13), m["dark"])
			box(root, Vector3(0.042, 0.115, 0.058), Vector3(0, -0.098, 0.045), m["polymer"], Vector3(0.2, 0, 0))
			box(root, Vector3(0.036, 0.21, 0.052), Vector3(0, -0.215, 0.078), m["dark"], Vector3(0.2, 0, 0))
			box(root, Vector3(0.052, 0.022, 0.064), Vector3(0, -0.318, 0.100), m["steel"], Vector3(0.2, 0, 0))
			box(root, Vector3(0.05, 0.045, 0.075), Vector3(0, 0.083, -0.015), m["dark"])
			sphere(root, 0.008, Vector3(0, 0.095, -0.045), m["sight_red"])
			box(root, Vector3(0.02, 0.02, 0.09), Vector3(0, -0.062, -0.17), m["polymer"])
			box(root, Vector3(0.012, 0.012, 0.062), Vector3(0, -0.055, -0.02), m["dark"])
		"ak47":
			box(root, Vector3(0.058, 0.088, 0.34), Vector3(0, 0, 0.02), m["dark"])
			box(root, Vector3(0.052, 0.03, 0.26), Vector3(0, 0.055, 0.0), m["steel"])
			box(root, Vector3(0.05, 0.088, 0.30), Vector3(0, -0.038, 0.32), m["wood"], Vector3(-0.10, 0, 0))
			box(root, Vector3(0.058, 0.115, 0.022), Vector3(0, -0.062, 0.468), m["dark"], Vector3(-0.10, 0, 0))
			box(root, Vector3(0.044, 0.125, 0.062), Vector3(0, -0.105, 0.105), m["wood_dark"], Vector3(0.26, 0, 0))
			box(root, Vector3(0.066, 0.062, 0.25), Vector3(0, -0.006, -0.285), m["wood"])
			box(root, Vector3(0.048, 0.042, 0.20), Vector3(0, 0.050, -0.265), m["wood_dark"])
			cyl(root, 0.014, 0.20, Vector3(0, 0.066, -0.37), m["steel"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.013, 0.38, Vector3(0, 0.014, -0.47), m["dark"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.020, 0.055, Vector3(0, 0.014, -0.675), m["steel"], Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.014, 0.075, 0.025), Vector3(0, 0.075, -0.615), m["dark"])
			box(root, Vector3(0.034, 0.03, 0.045), Vector3(0, 0.06, -0.12), m["dark"])
			box(root, Vector3(0.042, 0.11, 0.075), Vector3(0, -0.115, -0.055), m["gold"], Vector3(0.18, 0, 0))
			box(root, Vector3(0.040, 0.11, 0.075), Vector3(0, -0.205, -0.085), m["gold"], Vector3(0.42, 0, 0))
			box(root, Vector3(0.038, 0.10, 0.07), Vector3(0, -0.285, -0.132), m["gold"], Vector3(0.66, 0, 0))
			cyl(root, 0.010, 0.06, Vector3(0.038, 0.02, 0.10), m["steel"], Vector3(0, 0, PI / 2))
			box(root, Vector3(0.008, 0.018, 0.14), Vector3(0.032, 0.035, 0.09), m["steel"])
		"m4":
			box(root, Vector3(0.052, 0.072, 0.30), Vector3(0, 0.025, -0.02), m["dark"])
			box(root, Vector3(0.052, 0.062, 0.23), Vector3(0, -0.032, 0.02), m["steel"])
			cyl(root, 0.021, 0.23, Vector3(0, 0.012, 0.26), m["dark"], Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.052, 0.105, 0.21), Vector3(0, -0.022, 0.35), m["polymer"])
			box(root, Vector3(0.058, 0.125, 0.024), Vector3(0, -0.022, 0.462), m["rubber"])
			box(root, Vector3(0.042, 0.115, 0.058), Vector3(0, -0.112, 0.085), m["polymer"], Vector3(0.32, 0, 0))
			box(root, Vector3(0.036, 0.18, 0.068), Vector3(0, -0.145, 0.005), m["steel"], Vector3(0.12, 0, 0))
			box(root, Vector3(0.058, 0.068, 0.30), Vector3(0, 0.012, -0.30), m["polymer"])
			box(root, Vector3(0.032, 0.018, 0.31), Vector3(0, 0.054, -0.30), m["steel"])
			for i in range(5):
				box(root, Vector3(0.06, 0.014, 0.02), Vector3(0, -0.012, -0.20 - i * 0.05), m["dark"])
			cyl(root, 0.029, 0.27, Vector3(0, 0.016, -0.59), m["polymer"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.031, 0.022, Vector3(0, 0.016, -0.735), m["dark"], Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.018, 0.05, 0.03), Vector3(0, 0.07, -0.41), m["dark"])
			box(root, Vector3(0.034, 0.035, 0.03), Vector3(0, 0.07, 0.075), m["dark"])
			box(root, Vector3(0.06, 0.02, 0.035), Vector3(0, 0.066, 0.115), m["steel"])
		"awp":
			box(root, Vector3(0.064, 0.105, 0.44), Vector3(0, -0.008, 0.22), m["olive"])
			box(root, Vector3(0.07, 0.034, 0.22), Vector3(0, 0.055, 0.25), m["olive_dark"])
			box(root, Vector3(0.066, 0.13, 0.025), Vector3(0, -0.02, 0.452), m["rubber"])
			box(root, Vector3(0.056, 0.13, 0.075), Vector3(0, -0.105, 0.105), m["olive_dark"], Vector3(0.27, 0, 0))
			box(root, Vector3(0.066, 0.082, 0.31), Vector3(0, 0.012, -0.035), m["olive_dark"])
			box(root, Vector3(0.05, 0.072, 0.11), Vector3(0, -0.058, -0.02), m["dark"])
			cyl(root, 0.020, 0.62, Vector3(0, 0.024, -0.50), m["dark"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.029, 0.095, Vector3(0, 0.024, -0.845), m["steel"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.030, 0.32, Vector3(0, 0.125, -0.06), m["polymer"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.043, 0.12, Vector3(0, 0.125, -0.255), m["polymer"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.037, 0.10, Vector3(0, 0.125, 0.135), m["polymer"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.036, 0.006, Vector3(0, 0.125, -0.317), m["glass"], Vector3(PI / 2, 0, 0))
			cyl(root, 0.031, 0.006, Vector3(0, 0.125, 0.187), m["glass"], Vector3(PI / 2, 0, 0))
			box(root, Vector3(0.028, 0.065, 0.035), Vector3(0, 0.075, -0.16), m["dark"])
			box(root, Vector3(0.028, 0.065, 0.035), Vector3(0, 0.075, 0.055), m["dark"])

static func _build_pistol(root: Node3D, m: Dictionary, s: float, slide_mat: Material, suppressor: bool, boxy: bool) -> void:
	box(root, Vector3(0.048 * s, 0.060 * s, 0.245 * s), Vector3(0, 0.038 * s, -0.055 * s), slide_mat)
	if boxy:
		box(root, Vector3(0.050 * s, 0.022 * s, 0.20 * s), Vector3(0, 0.022 * s, -0.05 * s), m["dark"])
	else:
		box(root, Vector3(0.036 * s, 0.014 * s, 0.18 * s), Vector3(0, 0.070 * s, -0.06 * s), m["steel"])
	box(root, Vector3(0.044 * s, 0.042 * s, 0.205 * s), Vector3(0, -0.005 * s, -0.04 * s), m["polymer"])
	cyl(root, 0.0125 * s, 0.07 * s, Vector3(0, 0.038 * s, -0.19 * s), m["steel"], Vector3(PI / 2, 0, 0))
	if suppressor:
		cyl(root, 0.027 * s, 0.21 * s, Vector3(0, 0.038 * s, -0.285 * s), m["polymer"], Vector3(PI / 2, 0, 0), 40)
		cyl(root, 0.029 * s, 0.015 * s, Vector3(0, 0.038 * s, -0.385 * s), m["steel"], Vector3(PI / 2, 0, 0), 40)
	box(root, Vector3(0.047 * s, 0.135 * s, 0.068 * s), Vector3(0, -0.095 * s, 0.055 * s), m["polymer"], Vector3(0.22, 0, 0))
	for i in range(3):
		box(root, Vector3(0.050 * s, 0.012 * s, 0.062 * s), Vector3(0, -0.066 * s - i * 0.03 * s, 0.031 * s + i * 0.007 * s), m["rubber"], Vector3(0.22, 0, 0))
	box(root, Vector3(0.050 * s, 0.016 * s, 0.075 * s), Vector3(0, -0.165 * s, 0.080 * s), m["steel"], Vector3(0.22, 0, 0))
	box(root, Vector3(0.020 * s, 0.012 * s, 0.065 * s), Vector3(0, -0.046 * s, -0.012 * s), m["dark"])
	box(root, Vector3(0.016 * s, 0.036 * s, 0.012 * s), Vector3(0, -0.036 * s, -0.040 * s), m["dark"])
	box(root, Vector3(0.032 * s, 0.012 * s, 0.018 * s), Vector3(0, 0.074 * s, 0.055 * s), m["dark"])
	box(root, Vector3(0.012 * s, 0.014 * s, 0.02 * s), Vector3(0, 0.076 * s, -0.17 * s), m["dark"])
	# slide serrations
	for i in range(4):
		box(root, Vector3(0.051 * s, 0.045 * s, 0.008 * s), Vector3(0, 0.038 * s, 0.015 * s + i * 0.013 * s), m["steel"])

# ---------- First-person viewmodel ----------

static func _flash_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var d := Vector2(x - (size - 1) * 0.5, y - (size - 1) * 0.5) / (size * 0.5)
			var r := d.length()
			var ang := d.angle()
			var core := exp(-r * r * 18.0)
			var spike := pow(maxf(0.0, cos(ang * 4.0)), 8.0) * pow(maxf(0.0, 1.0 - r * 1.15), 1.6)
			var spike2 := pow(maxf(0.0, cos(ang * 4.0 + PI * 0.25)), 14.0) * pow(maxf(0.0, 1.0 - r * 1.4), 2.2) * 0.55
			var a := clampf(core + spike * 1.15 + spike2, 0.0, 1.0)
			var col := Color(1.0, 0.95 - r * 0.35, 0.72 - r * 0.6, a)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _finger(root: Node3D, pts: Array, r: float, material: Material) -> void:
	for i in pts.size() - 1:
		CSCharacterModel.limb(root, pts[i], pts[i + 1], r * (1.0 - i * 0.12), r * (0.88 - i * 0.12), material)

static func _arm(root: Node3D, wrist: Vector3, palm: Vector3, elbow: Vector3, m: Dictionary) -> void:
	CSCharacterModel.limb(root, wrist, palm, 0.034, 0.038, m["glove"])
	CSCharacterModel.limb(root, elbow, wrist, 0.066, 0.040, m["sleeve"])
	CSCharacterModel.limb(root, wrist.lerp(elbow, 0.08), wrist, 0.046, 0.042, m["glove_pad"])  # cuff

static func _add_hands_vm(root: Node3D, id: String, m: Dictionary) -> void:
	var glove: Material = m["glove"]
	var is_pistol := id in ["usp", "glock", "deagle"]
	var is_knife := id == "knife"
	var g := Vector3(0, -0.100, 0.075) if not is_knife else Vector3(0, -0.075, 0.09)
	# Right hand: palm on the right side, fingers wrapped around the front.
	_arm(root, g + Vector3(0.04, -0.035, 0.075), g + Vector3(0.032, 0.0, 0.01), g + Vector3(0.20, -0.30, 0.52), m)
	for i in 4:
		var y := Vector3(0, 0.027 - i * 0.024, 0)
		if i == 0 and not is_knife:
			_finger(root, [g + Vector3(0.033, 0.04, 0.0), g + Vector3(0.028, 0.052, -0.05), g + Vector3(0.008, 0.048, -0.075)], 0.012, glove)
		else:
			_finger(root, [g + y + Vector3(0.036, 0, -0.005), g + y + Vector3(0.018, 0, -0.045), g + y + Vector3(-0.022, 0, -0.040)], 0.013, glove)
	_finger(root, [g + Vector3(0.022, 0.025, 0.035), g + Vector3(-0.028, 0.035, 0.01), g + Vector3(-0.032, 0.035, -0.03)], 0.015, glove)
	if is_knife:
		_arm(root, Vector3(-0.16, -0.22, 0.24), Vector3(-0.12, -0.17, 0.18), Vector3(-0.32, -0.42, 0.55), m)
		return
	if is_pistol:
		var l := g + Vector3(-0.032, -0.018, 0.0)
		_arm(root, l + Vector3(-0.035, -0.04, 0.07), l, l + Vector3(-0.22, -0.30, 0.50), m)
		for i in 3:
			var y := Vector3(0, 0.012 - i * 0.024, 0)
			_finger(root, [l + y, l + y + Vector3(0.012, 0, -0.058), l + y + Vector3(0.055, 0, -0.055)], 0.012, glove)
		_finger(root, [l + Vector3(-0.004, 0.025, 0.01), l + Vector3(0.002, 0.045, -0.045)], 0.015, glove)
	else:
		# Left hand cradles the handguard from below.
		var z := -0.20 if id == "mp9" else -0.29
		var l := Vector3(-0.035, -0.058, z)
		_arm(root, l + Vector3(-0.035, -0.035, 0.07), l, l + Vector3(-0.24, -0.30, 0.60), m)
		for i in 4:
			var o := Vector3(0, 0, -0.045 + i * 0.027)
			_finger(root, [l + o, l + o + Vector3(0.05, -0.012, 0), l + o + Vector3(0.078, 0.038, 0)], 0.013, glove)
		_finger(root, [l + Vector3(-0.006, 0.01, 0.03), l + Vector3(-0.012, 0.05, -0.005), l + Vector3(-0.008, 0.058, -0.045)], 0.015, glove)

static func _add_awp_bolt_viewmodel(root: Node3D, m: Dictionary) -> void:
	# Keep the bolt as its own pivot so it can cycle independently of the baked rifle mesh.
	var bolt := Node3D.new()
	bolt.name = "AWP_Bolt"
	bolt.position = Vector3(0.047, 0.045, 0.055)
	box(bolt, Vector3(0.026, 0.026, 0.13), Vector3.ZERO, m["steel"])
	box(bolt, Vector3(0.034, 0.018, 0.055), Vector3(0.012, 0.006, 0.005), m["dark"])
	box(bolt, Vector3(0.012, 0.012, 0.052), Vector3(0.025, 0.012, 0.01), m["steel_light"])
	cyl(bolt, 0.010, 0.055, Vector3(0.043, 0.018, 0.01), m["steel"], Vector3(0, 0, PI / 2))
	sphere(bolt, 0.022, Vector3(0.071, 0.018, 0.01), m["steel_light"])
	root.add_child(bolt)

	# A small brass case is visible only during extraction/ejection.
	var shell := Node3D.new()
	shell.name = "AWP_EjectedCase"
	shell.visible = false
	var brass := mat(Color(0.72, 0.48, 0.16), 0.78, 0.28)
	cyl(shell, 0.008, 0.045, Vector3.ZERO, brass, Vector3(PI / 2, 0, 0), 12)
	cyl(shell, 0.0095, 0.006, Vector3(0, 0, 0.022), brass, Vector3(PI / 2, 0, 0), 12)
	root.add_child(shell)

static func build_viewmodel(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Viewmodel"
	var m := _mats()
	_build_gun_model(root, id)
	_add_hands_vm(root, id, m)
	CSMeshMerge.merge(root)	
	if id == "awp":
		_add_awp_bolt_viewmodel(root, m)

	# Muzzle flash: crossed additive quads + point light.
	var flash := Node3D.new()
	flash.name = "MuzzleFlash"
	flash.position = Vector3(0.0, 0.03, float(MUZZLE_Z.get(id, -0.5)))
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_texture = _flash_texture()
	flash_mat.albedo_color = Color(1.0, 0.92, 0.72)
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash_mat.disable_receive_shadows = true
	for spec in [[0.34, 0.0], [0.26, PI * 0.25]]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(spec[0], spec[0])
		q.mesh = qm
		q.material_override = flash_mat
		q.rotation.z = spec[1]
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.add_child(q)
	# forward-pointing tongue of flame
	var tongue := MeshInstance3D.new()
	var tm := QuadMesh.new()
	tm.size = Vector2(0.16, 0.42)
	tongue.mesh = tm
	tongue.material_override = flash_mat
	tongue.rotation = Vector3(-PI * 0.5, 0, 0)
	tongue.position = Vector3(0, 0, -0.19)
	tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.add_child(tongue)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.36)
	light.light_energy = 2.6
	light.omni_range = 5.5
	flash.add_child(light)
	flash.visible = false
	root.add_child(flash)

	var rest: Array = VM_REST.get(id, [Vector3(0.23, -0.23, -0.42), Vector3.ZERO])
	root.position = rest[0]
	root.rotation_degrees = rest[1]
	root.set_meta("rest_pos", rest[0])
	root.set_meta("rest_rot", rest[1])
	return root

# ---------- World gun for bots ----------

static func build_world_gun(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Gun"
	_build_gun_model(root, id if id in ["knife", "ak47", "m4", "awp", "mp9", "deagle", "usp", "glock"] else "usp")
	var m := _mats()
	# simple hands on the grip so the weapon doesn't float
	box(root, Vector3(0.085, 0.095, 0.10), Vector3(0.008, -0.095, 0.075), m["glove"], Vector3(0.2, 0, 0))
	if not id in ["usp", "glock", "deagle"]:
		box(root, Vector3(0.095, 0.078, 0.15), Vector3(-0.006, -0.03, -0.29), m["glove"])
	CSMeshMerge.merge(root)
	return root
