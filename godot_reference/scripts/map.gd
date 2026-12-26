class_name CSMap
extends Node3D
## Compact three-variant arena: Dust2 base plus mirrored Mirage/Inferno-inspired layouts.
## A site + CT ramp, B site + tunnels, B doors and window. Grid A* navigation.

const CELL := 3.0
const GRID_W := 24
const GRID_H := 22
const WALL_H := 4.6
const OUTER_H := 8.4

# Legend: '#' = wall, '.' = walkable.
#      x: 0         1         2
#         012345678901234567890123
const BASE_LAYOUT := [
	"########################",  # 0  outer north wall
	"#########.....##......##",  # 1  CT spawn | A site
	"#......##.............##",  # 2  B site | CT spawn | CT ramp | A site
	"#......##.............##",  # 3
	"#........#...#........##",  # 4  B | B doors | mid | ramp | A
	"#......###...###......##",  # 5
	"#......###............##",  # 6  B | mid | catwalk | A
	"#......###.......##..###",  # 7  B | mid | catwalk | long entry
	"#............######...##",  # 8  B | window passage | mid | long
	"##..######...######...##",  # 9  tunnels | mid | long
	"##..######...######...##",  # 10
	"##..######...######...##",  # 11
	"##..######..########..##",  # 12 mid doors | long doors
	"##..######..########..##",  # 13
	"##..######..#######...##",  # 14 long lower
	"##..######..#######...##",  # 15
	"##..........#######...##",  # 16 tunnels -> T spawn
	"##....................##",  # 17 T spawn | long lower
	"###########...........##",  # 18 T spawn
	"###########.........####",  # 19
	"###########.........####",  # 20
	"########################",  # 21 outer south wall
]

const MIRAGE_LAYOUT := [
	"########################",
	"##......##....##......##",
	"##......##....##......##",
	"##....................##",
	"##..####..####..####..##",
	"##..####..####..####..##",
	"##......##....##......##",
	"####.####......####.####",
	"##......##....##......##",
	"##......##....##......##",
	"##....................##",
	"##......####..##......##",
	"##......####..##......##",
	"##....................##",
	"##..####..##..####....##",
	"##..####..##..####....##",
	"##......##....##......##",
	"##......##....##......##",
	"##....................##",
	"##......##....##......##",
	"##......##....##......##",
	"########################",
]
const INFERNO_LAYOUT := [
	"########################",
	"##......####....####..##",
	"##......####....####..##",
	"##....................##",
	"####..##..######..##..##",
	"##....##....##....##..##",
	"##....####....####....##",
	"##....................##",
	"##..####......####....##",
	"##....##......##......##",
	"##....##......##......##",
	"##....................##",
	"##..####......####....##",
	"##..####......####....##",
	"##....##....##....##..##",
	"##....##....##....##..##",
	"##....................##",
	"##......####....####..##",
	"##......####....####..##",
	"##....................##",
	"##....................##",
	"########################",
]

var LAYOUT: Array = []
var map_variant: int = 0 # 0 Dust2, 1 Mirage-inspired, 2 Inferno-inspired
var map_name: String = "Dust2"

# Open cells occupied by crates: excluded from the A* graph so bots route around them.
const BLOCKED := [
	Vector2i(17, 1), Vector2i(20, 2), Vector2i(21, 5), Vector2i(18, 5), Vector2i(16, 3),
	Vector2i(2, 3), Vector2i(5, 2), Vector2i(1, 6), Vector2i(4, 7), Vector2i(6, 6),
	Vector2i(10, 7), Vector2i(12, 9),
	Vector2i(19, 10), Vector2i(21, 16),
	Vector2i(14, 19), Vector2i(17, 18),
	Vector2i(15, 3),
]

var walls: Array[Vector2i] = []
var crates: Array[Dictionary] = []
var site_a := Vector3.ZERO
var site_b := Vector3.ZERO
var t_spawns: Array[Vector3] = []
var ct_spawns: Array[Vector3] = []
var _nav: Dictionary = {}

# Shared materials (created in _build)
var _m_wall_main: StandardMaterial3D
var _m_wall_dark: StandardMaterial3D
var _m_trim: StandardMaterial3D
var _m_trim_light: StandardMaterial3D
var _m_wood: StandardMaterial3D
var _m_wood_leaf: StandardMaterial3D
var _m_iron: StandardMaterial3D
var _tex_mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	_configure_variant()
	_build()

func _configure_variant() -> void:
	map_name = ["Dust2", "Mirage", "Inferno"][clampi(map_variant, 0, 2)]
	LAYOUT = BASE_LAYOUT.duplicate() if map_variant == 0 else (MIRAGE_LAYOUT.duplicate() if map_variant == 1 else INFERNO_LAYOUT.duplicate())

func _variant_cell_to_world(x: int, y: int) -> Vector3:
	return cell_to_world(x, y)

static func cell_to_world(i: int, j: int) -> Vector3:
	return Vector3((float(i) - float(GRID_W - 1) * 0.5) * CELL, 0.0, (float(j) - float(GRID_H - 1) * 0.5) * CELL)

static func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL + float(GRID_W - 1) * 0.5), roundi(p.z / CELL + float(GRID_H - 1) * 0.5))

static func boundary_x(col_left: int) -> float:
	# world x of the border between column col_left and col_left + 1
	return (float(col_left) - float(GRID_W - 1) * 0.5 + 0.5) * CELL

static func boundary_z(row_top: int) -> float:
	# world z of the border between row row_top and row_top + 1
	return (float(row_top) - float(GRID_H - 1) * 0.5 + 0.5) * CELL

func is_walkable(i: int, j: int) -> bool:
	if i < 0 or j < 0 or i >= GRID_W or j >= GRID_H:
		return false
	return LAYOUT[j][i] == "."

# ---------- Procedural textures ----------

static func _make_tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_sandstone_tex() -> ImageTexture:
	var size := 1024
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var bw := 256
	var bh := 128
	var row_cols: Array = []
	for row in range(8):
		var cols: Array = []
		for k in range(6):
			var v := rng.randf_range(-0.055, 0.055)
			var warm := rng.randf_range(-0.025, 0.035)
			cols.append(Color(0.66 + v + warm, 0.555 + v, 0.415 + v - warm * 0.6))
		row_cols.append(cols)
	for y in range(size):
		var row := floori(float(y) / float(bh))
		var offset := 128 if (row % 2 == 1) else 0
		var by := y % bh
		var cols: Array = row_cols[row % 8]
		var streak := sin(float(y) * 0.055) * 0.014 + sin(float(y) * 0.17) * 0.006
		for x in range(size):
			var sx := (x + offset) % size
			var bx := sx % bw
			var idx := floori(float(sx) / float(bw))
			var n := rng.randf_range(-0.022, 0.022) + sin(float(x) * 0.031 + float(y) * 0.017) * 0.008
			var c := Color(0, 0, 0)
			if by < 8 or bx < 8:
				var m := 0.40 + rng.randf_range(-0.025, 0.025)
				c = Color(m * 0.96, m * 0.84, m * 0.68)
			else:
				var base: Color = cols[idx % cols.size()]
				var edge := 0.0
				if by < 18 or bx < 18:
					edge = -0.075 * (1.0 - minf(minf(float(by - 8), float(bx - 8)) / 10.0, 1.0))
				elif by > bh - 10 or bx > bw - 10:
					edge = 0.035
				var g := n + streak + edge
				c = Color(base.r + g, base.g + g * 0.95, base.b + g * 0.85)
			img.set_pixel(x, y, c)
	return _make_tex(img)

static func _make_floor_tex() -> ImageTexture:
	var size := 1024
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var tile := 512
	var tile_cols: Array = []
	for k in range(4):
		var v := rng.randf_range(-0.045, 0.045)
		tile_cols.append(Color(0.60 + v, 0.525 + v * 0.95, 0.425 + v * 0.85))
	for y in range(size):
		var ty := y / tile
		var ly := y % tile
		for x in range(size):
			var tx := x / tile
			var lx := x % tile
			var base: Color = tile_cols[(ty * 2 + tx) % 4]
			var n := rng.randf_range(-0.030, 0.030)
			var c: Color
			if lx < 8 or ly < 8:
				var m := 0.38 + rng.randf_range(-0.025, 0.025)
				c = Color(m, m * 0.88, m * 0.72)
			else:
				var grain := sin(float(x) * 0.0225 + float(y) * 0.0085) * 0.014 + sin(float(x) * 0.065 - float(y) * 0.045) * 0.008
				var edge := 0.0
				if lx < 24 or ly < 24:
					edge = -0.05 * (1.0 - minf(minf(float(lx - 8), float(ly - 8)) / 16.0, 1.0))
				var g := n + grain + edge
				c = Color(base.r + g, base.g + g * 0.95, base.b + g * 0.85)
			img.set_pixel(x, y, c)
	return _make_tex(img)

static func _make_crate_tex() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in range(size):
		for x in range(size):
			var frame := x < 16 or x > size - 17 or y < 16 or y > size - 17
			var plank_y := y % 40
			var gap := plank_y < 3
			var grain := sin(float(x) * 0.09 + sin(float(y) * 0.23) * 1.6) * 0.035 + sin(float(x) * 0.31) * 0.012
			var n := rng.randf_range(-0.022, 0.022)
			var c: Color
			if frame:
				var b := 0.30 + grain * 0.6 + n
				c = Color(b, b * 0.68, b * 0.40)
			elif gap:
				var b2 := 0.17 + n
				c = Color(b2, b2 * 0.7, b2 * 0.42)
			else:
				var b3 := 0.45 + grain + n
				c = Color(b3, b3 * 0.67, b3 * 0.39)
			# metal corner brackets with rivets
			var in_corner := (x < 30 or x > size - 31) and (y < 30 or y > size - 31)
			if in_corner:
				var metal := 0.30 + sin((x + y) * 0.5) * 0.02 + n
				c = Color(metal, metal * 1.02, metal * 1.06)
				var rx := 22 if x < 128 else size - 23
				var ry := 22 if y < 128 else size - 23
				if (x - rx) * (x - rx) + (y - ry) * (y - ry) < 10:
					c = Color(0.62, 0.63, 0.66)
			img.set_pixel(x, y, c)
	return _make_tex(img)

func _make_textured_mat(tex: Texture2D, uv_scale: Vector3, tint: Color = Color(1, 1, 1), rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.uv1_scale = uv_scale
	m.roughness = rough
	m.texture_filter = _filter_for_quality()
	_tex_mats.append(m)
	return m

func _tri_mat(tex: Texture2D, tile: float, tint: Color, rough: float) -> StandardMaterial3D:
	# World-space triplanar tiling: every face tiles seamlessly at `tile` metres.
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(1.0 / tile, 1.0 / tile, 1.0 / tile)
	m.uv1_triplanar_sharpness = 2.0
	m.texture_filter = _filter_for_quality()
	_tex_mats.append(m)
	return m

func _filter_for_quality() -> int:
	if CSSettings.aniso:
		return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func set_anisotropic_filtering(enabled: bool) -> void:
	var f: int = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if enabled else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for m in _tex_mats:
		if m != null:
			m.texture_filter = f

func _flat_mat(color: Color, rough: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m

# ---------- Geometry helpers ----------

func _add_box(pos: Vector3, size: Vector3, material: Material, layer: int = 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)
	return body

func _add_visual_box(parent: Node, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_visual_cyl(parent: Node, pos: Vector3, radius: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO, segs: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _add_barrel(pos: Vector3, body_mat: Material, band_mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.40
	cyl.height = 1.05
	shape.shape = cyl
	shape.position = Vector3(0, 0.525, 0)
	sb.add_child(shape)
	_add_visual_cyl(sb, Vector3(0, 0.525, 0), 0.40, 1.05, body_mat, Vector3.ZERO, 20)
	_add_visual_cyl(sb, Vector3(0, 0.30, 0), 0.412, 0.07, band_mat, Vector3.ZERO, 20)
	_add_visual_cyl(sb, Vector3(0, 0.78, 0), 0.412, 0.07, band_mat, Vector3.ZERO, 20)
	_add_visual_cyl(sb, Vector3(0, 1.055, 0), 0.36, 0.025, band_mat, Vector3.ZERO, 20)
	_add_visual_cyl(sb, Vector3(0, 1.072, 0.12), 0.05, 0.04, band_mat, Vector3.ZERO, 12)
	add_child(sb)

func _add_crate(pos: Vector3, size: Vector3, wood: Material, frame: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var core := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x - 0.05, size.y - 0.05, size.z - 0.05)
	core.mesh = bm
	core.material_override = wood
	body.add_child(core)
	# horizontal belts + vertical corner posts in dark wood
	for sy in [-1.0, 1.0]:
		_add_visual_box(body, Vector3(0, sy * (size.y * 0.5 - 0.11), 0), Vector3(size.x + 0.04, 0.11, size.z + 0.04), frame)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_visual_box(body, Vector3(sx * (size.x * 0.5 - 0.05), 0, sz * (size.z * 0.5 - 0.05)), Vector3(0.11, size.y + 0.04, 0.11), frame)
	add_child(body)
	return body

func _add_crate_stack(top_size: float, y0: float, parent: StaticBody3D, wood: Material, frame: Material) -> void:
	# Smaller crate resting on top of the main box (visual only).
	var core := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(top_size - 0.04, top_size - 0.04, top_size - 0.04)
	core.mesh = bm
	core.material_override = wood
	core.position = Vector3(0.04, y0 + top_size * 0.5, -0.03)
	parent.add_child(core)
	for sy in [-1.0, 1.0]:
		_add_visual_box(parent, Vector3(0.04, y0 + top_size * 0.5 + sy * (top_size * 0.5 - 0.07), -0.03), Vector3(top_size + 0.03, 0.08, top_size + 0.03), frame)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_visual_box(parent, Vector3(0.04 + sx * (top_size * 0.5 - 0.04), y0 + top_size * 0.5, -0.03 + sz * (top_size * 0.5 - 0.04)), Vector3(0.08, top_size + 0.03, 0.08), frame)

# ---------- Doors, awnings, bridges ----------

func _add_leaf(pivot: Node3D, length: float, height: float) -> void:
	# A wooden door leaf built along local +X from the hinge at the pivot origin.
	_add_visual_box(pivot, Vector3(length * 0.5, height * 0.5, 0.0), Vector3(length, height, 0.09), _m_wood_leaf)
	for k in range(3):
		var yy := height * (0.22 + 0.28 * float(k))
		_add_visual_box(pivot, Vector3(length * 0.5, yy, 0.0), Vector3(length * 0.94, 0.13, 0.125), _m_wood)
	for sz in [-1.0, 1.0]:
		_add_visual_box(pivot, Vector3(length - 0.22, height * 0.5, sz * 0.075), Vector3(0.07, height * 0.24, 0.05), _m_iron)
		_add_visual_box(pivot, Vector3(length * 0.5, height - 0.10, sz * 0.07), Vector3(length * 0.98, 0.07, 0.04), _m_iron)
		_add_visual_box(pivot, Vector3(length * 0.5, 0.10, sz * 0.07), Vector3(length * 0.98, 0.07, 0.04), _m_iron)
	_add_visual_box(pivot, Vector3(0.10, height * 0.5, 0.0), Vector3(0.14, height, 0.13), _m_wood)

func _add_doorway(cx: float, cz: float, width: float, height: float, along_x: bool, thickness: float, leaves: int = 2, open_toward: float = 1.0, angle_deg: float = 104.0) -> void:
	## along_x = true: opening spans the X axis (plane faces Z). Otherwise the opening spans Z.
	var hdr_h := WALL_H - height
	var hdr_y := height + hdr_h * 0.5
	if along_x:
		_add_box(Vector3(cx, hdr_y, cz), Vector3(width, hdr_h, thickness), _m_wall_main, 1)
		_add_visual_box(self, Vector3(cx, WALL_H + 0.08, cz), Vector3(width + 0.14, 0.20, thickness + 0.14), _m_trim_light)
		_add_visual_box(self, Vector3(cx, height + 0.03, cz), Vector3(width + 0.10, 0.16, thickness + 0.10), _m_trim)
		for s in [-1.0, 1.0]:
			_add_visual_box(self, Vector3(cx + s * (width * 0.5 - 0.15), height * 0.5, cz), Vector3(0.30, height, thickness * 0.55 + 0.12), _m_wood)
		_add_visual_box(self, Vector3(cx, height - 0.16, cz), Vector3(width, 0.32, thickness * 0.55 + 0.12), _m_wood)
		if leaves > 0:
			var llen := width * 0.5 - 0.36
			var lh := height - 0.44
			var ang := deg_to_rad(angle_deg)
			var swing := ang if open_toward < 0.0 else -ang
			# left hinge leaf extends +X; right hinge leaf extends -X (mirrored with rotation.y + PI).
			var pl := Node3D.new()
			pl.position = Vector3(cx - (width * 0.5 - 0.30), 0, cz)
			pl.rotation.y = swing
			add_child(pl)
			_add_leaf(pl, llen, lh)
			if leaves >= 2:
				var pr := Node3D.new()
				pr.position = Vector3(cx + (width * 0.5 - 0.30), 0, cz)
				pr.rotation.y = PI - swing
				add_child(pr)
				_add_leaf(pr, llen, lh)
	else:
		_add_box(Vector3(cx, hdr_y, cz), Vector3(thickness, hdr_h, width), _m_wall_main, 1)
		_add_visual_box(self, Vector3(cx, WALL_H + 0.08, cz), Vector3(thickness + 0.14, 0.20, width + 0.14), _m_trim_light)
		_add_visual_box(self, Vector3(cx, height + 0.03, cz), Vector3(thickness + 0.10, 0.16, width + 0.10), _m_trim)
		for s in [-1.0, 1.0]:
			_add_visual_box(self, Vector3(cx, height * 0.5, cz + s * (width * 0.5 - 0.15)), Vector3(thickness * 0.55 + 0.12, height, 0.30), _m_wood)
		_add_visual_box(self, Vector3(cx, height - 0.16, cz), Vector3(thickness * 0.55 + 0.12, 0.32, width), _m_wood)
		if leaves > 0:
			var llen2 := width * 0.5 - 0.36
			var lh2 := height - 0.44
			var ang2 := deg_to_rad(angle_deg)
			var swing2 := ang2 if open_toward > 0.0 else -ang2
			# lower-z hinge leaf extends +Z (base rotation -PI/2); upper-z leaf extends -Z (+PI/2).
			var pl2 := Node3D.new()
			pl2.position = Vector3(cx, 0, cz - (width * 0.5 - 0.30))
			pl2.rotation.y = -PI * 0.5 + swing2
			add_child(pl2)
			_add_leaf(pl2, llen2, lh2)
			if leaves >= 2:
				var pr2 := Node3D.new()
				pr2.position = Vector3(cx, 0, cz + (width * 0.5 - 0.30))
				pr2.rotation.y = PI * 0.5 - swing2
				add_child(pr2)
				_add_leaf(pr2, llen2, lh2)

func _add_gate(cx: float, cz: float, width: float, height: float, along_x: bool) -> void:
	# Timber portal (two posts + lintel), used for the tunnel mouth.
	if along_x:
		for s in [-1.0, 1.0]:
			_add_visual_box(self, Vector3(cx + s * (width * 0.5 + 0.12), height * 0.5, cz), Vector3(0.30, height, 0.42), _m_wood)
		_add_visual_box(self, Vector3(cx, height + 0.16, cz), Vector3(width + 0.9, 0.36, 0.48), _m_wood)
	else:
		for s in [-1.0, 1.0]:
			_add_visual_box(self, Vector3(cx, height * 0.5, cz + s * (width * 0.5 + 0.12)), Vector3(0.42, height, 0.30), _m_wood)
		_add_visual_box(self, Vector3(cx, height + 0.16, cz), Vector3(0.48, 0.36, width + 0.9), _m_wood)

func _add_bridge(center: Vector3, size: Vector3) -> void:
	_add_visual_box(self, center, size, _m_wall_main)
	_add_visual_box(self, center + Vector3(0, size.y * 0.5 + 0.15, 0), Vector3(size.x + 0.18, 0.30, size.z + 0.18), _m_trim_light)
	if size.x > size.z:
		for s in [-1.0, 1.0]:
			_add_visual_box(self, center + Vector3(0, size.y * 0.5 + 0.55, s * (size.z * 0.5 - 0.16)), Vector3(size.x * 0.82, 0.55, 0.22), _m_trim)
	else:
		for s in [-1.0, 1.0]:
			_add_visual_box(self, center + Vector3(s * (size.x * 0.5 - 0.16), size.y * 0.5 + 0.55, 0), Vector3(0.22, 0.55, size.z * 0.82), _m_trim)

func _add_awning(wall_z: float, front_z: float, x0: float, x1: float, y_wall: float, y_front: float, stripe_a: Color, stripe_b: Color) -> void:
	var n := maxi(4, int(round((x1 - x0) / 0.8)))
	var w := (x1 - x0) / float(n)
	var dz := front_z - wall_z
	var slope := atan2(y_wall - y_front, absf(dz))
	var length := sqrt(dz * dz + (y_wall - y_front) * (y_wall - y_front))
	for k in range(n):
		var mat := _flat_mat(stripe_a if k % 2 == 0 else stripe_b, 0.92)
		var x := x0 + (k + 0.5) * w
		_add_visual_box(self, Vector3(x, (y_wall + y_front) * 0.5, (wall_z + front_z) * 0.5), Vector3(w + 0.01, 0.05, length), mat, Vector3(slope if dz > 0.0 else -slope, 0, 0))
		_add_visual_box(self, Vector3(x, y_front - 0.16, front_z), Vector3(w + 0.01, 0.30, 0.045), mat)
	for s in [x0 + 0.12, x1 - 0.12]:
		_add_visual_box(self, Vector3(s, y_front * 0.5, front_z), Vector3(0.10, y_front, 0.10), _m_wood)

func _add_lantern(pos: Vector3, energy: float, light_range: float) -> void:
	_add_visual_box(self, pos + Vector3(0, 0.22, 0), Vector3(0.46, 0.05, 0.46), _m_iron)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.78, 0.45)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.66, 0.32)
	glow.emission_energy_multiplier = 3.2
	_add_visual_box(self, pos, Vector3(0.30, 0.34, 0.30), glow)
	for s in [-1.0, 1.0]:
		_add_visual_box(self, pos + Vector3(s * 0.16, 0, 0), Vector3(0.04, 0.40, 0.34), _m_iron)
		_add_visual_box(self, pos + Vector3(0, 0, s * 0.16), Vector3(0.34, 0.40, 0.04), _m_iron)
	var light := OmniLight3D.new()
	light.position = pos - Vector3(0, 0.05, 0)
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.3
	add_child(light)

func _add_wall_letter(text: String, pos: Vector3, yaw_deg: float, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 220
	lbl.pixel_size = 0.011
	lbl.modulate = color
	lbl.outline_size = 0
	lbl.shaded = true
	lbl.double_sided = false
	lbl.position = pos
	lbl.rotation.y = deg_to_rad(yaw_deg)
	add_child(lbl)

# ---------- Build ----------

func _wall_runs() -> Array:
	var runs: Array = []
	for j in range(GRID_H):
		var i := 0
		while i < GRID_W:
			if LAYOUT[j][i] != "#":
				i += 1
				continue
			var i0 := i
			while i < GRID_W and LAYOUT[j][i] == "#":
				i += 1
			var i1 := i - 1
			if j == 0 or j == GRID_H - 1:
				# Chop the long perimeter wall into building-sized blocks of varying height.
				var s := i0
				while s <= i1:
					var chunk := 3 + ((s * 5 + j * 3) % 4)
					var e := mini(i1, s + chunk - 1)
					runs.append([s, e, j])
					s = e + 1
			else:
				runs.append([i0, i1, j])
	return runs

func _add_wall_run(i0: int, i1: int, j: int, mats: Array) -> void:
	for i in range(i0, i1 + 1):
		walls.append(Vector2i(i, j))
	var n := i1 - i0 + 1
	var edge_row := j == 0 or j == GRID_H - 1
	var edge_col := (i0 == 0 and i1 == 0) or (i0 == GRID_W - 1 and i1 == GRID_W - 1)
	var h := WALL_H
	if edge_row or edge_col:
		h = OUTER_H + float((i0 * 7 + j * 13) % 4) * 0.5
	var cx := (float(i0) + float(i1)) * 0.5 - float(GRID_W - 1) * 0.5
	var p := Vector3(cx * CELL, h * 0.5, (float(j) - float(GRID_H - 1) * 0.5) * CELL)
	var w := float(n) * CELL
	var mat: Material = mats[(i0 * 5 + j * 3 + (i1 - i0) * 2) % mats.size()]
	var body := _add_box(p, Vector3(w, h, CELL), mat, 1)
	for i in range(i0, i1 + 1):
		_decorate_wall(i, j, h)
	_add_visual_box(body, Vector3(0, h * 0.5 + 0.11, 0), Vector3(w + 0.16, 0.24, CELL + 0.16), _m_trim_light)
	_add_visual_box(body, Vector3(0, -h * 0.5 + 0.22, 0), Vector3(w + 0.06, 0.44, CELL + 0.06), _m_trim)
	if edge_row or edge_col:
		_add_visual_box(body, Vector3(0, -h * 0.5 + 4.25, 0), Vector3(w + 0.10, 0.20, CELL + 0.10), _m_trim_light)

## Purely visual detail on every wall face that borders a walkable cell.
func _decorate_wall(i: int, j: int, h: float) -> void:
	var glass := _flat_mat(Color(0.10, 0.16, 0.20), 0.15, 0.6)
	var stain := _flat_mat(Color(0.52, 0.40, 0.27), 0.95)
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		if not is_walkable(i + d.x, j + d.y):
			continue
		var pick: int = absi(i * 73 + j * 151 + d.x * 17 + d.y * 43) % 9
		var yaw := atan2(float(d.x), float(d.y))
		var face := Node3D.new()
		face.position = cell_to_world(i, j) + Vector3(d.x, 0, d.y) * CELL * 0.5
		face.rotation.y = yaw
		add_child(face)
		# local space: x runs along the wall, z points out of it
		if pick <= 1 and h >= 3.4:
			# window with frame, sill and wooden shutters
			_add_visual_box(face, Vector3(0, 2.45, 0.015), Vector3(0.80, 1.00, 0.03), glass)
			_add_visual_box(face, Vector3(0, 3.02, 0.07), Vector3(1.04, 0.14, 0.14), _m_trim_light)
			_add_visual_box(face, Vector3(0, 1.90, 0.10), Vector3(1.10, 0.11, 0.20), _m_trim_light)
			_add_visual_box(face, Vector3(0, 2.45, 0.04), Vector3(0.05, 1.00, 0.03), _m_wood)
			for sx in [-0.62, 0.62]:
				_add_visual_box(face, Vector3(sx, 2.45, 0.05), Vector3(0.38, 1.02, 0.06), _m_wood_leaf)
				for k in 5:
					_add_visual_box(face, Vector3(sx, 2.09 + k * 0.18, 0.09), Vector3(0.32, 0.04, 0.02), _m_wood)
		elif pick == 2:
			# drain pipe with brackets
			_add_visual_cyl(face, Vector3(0.75, h * 0.5, 0.10), 0.055, h - 0.1, _m_iron, Vector3.ZERO, 10)
			for k in 3:
				_add_visual_box(face, Vector3(0.75, 0.6 + k * (h - 1.0) * 0.45, 0.06), Vector3(0.18, 0.05, 0.12), _m_iron)
		elif pick == 3:
			# rubble at the foot of the wall
			for k in 6:
				var sz := 0.06 + float((i + k * 5) % 4) * 0.035
				_add_visual_box(face, Vector3(-0.7 + k * 0.24, sz * 0.4, 0.10 + float((j + k) % 3) * 0.05), Vector3(sz * 1.5, sz, sz), stain, Vector3(0, k * 1.3, 0.2))
		elif pick == 4:
			# pilaster
			_add_visual_box(face, Vector3(-CELL * 0.45, h * 0.5, 0.05), Vector3(0.28, h, 0.12), _m_trim_light)
		elif pick == 5 and h >= 3.0:
			# electrical box with conduit
			_add_visual_box(face, Vector3(0.3, 1.7, 0.07), Vector3(0.42, 0.52, 0.14), _m_iron)
			_add_visual_cyl(face, Vector3(0.3, (h + 1.96) * 0.5, 0.05), 0.022, h - 1.96, _m_iron, Vector3.ZERO, 8)

static func _baked_tex(path: String, fallback: Callable) -> Texture2D:
	# Prefer the PNG baked by tools/bake_textures.gd; fall back to runtime generation
	# when the textures folder is missing (e.g. a fresh source checkout).
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res
	return fallback.call()

func _build() -> void:
	var sandstone_tex: Texture2D = _baked_tex("res://textures/sandstone.png", _make_sandstone_tex)
	var floor_tex: Texture2D = _baked_tex("res://textures/floor.png", _make_floor_tex)
	var crate_tex: Texture2D = _baked_tex("res://textures/crate.png", _make_crate_tex)

	var wall_tint := Color(0.92, 0.96, 0.93) if map_variant == 1 else (Color(0.93, 0.82, 0.73) if map_variant == 2 else Color(1.0, 0.99, 0.97))
	_m_wall_main = _tri_mat(sandstone_tex, 3.0, wall_tint, 0.92)
	var wall_b := _tri_mat(sandstone_tex, 3.0, wall_tint * Color(0.92, 0.92, 0.92), 0.94)
	var wall_c := _tri_mat(sandstone_tex, 3.0, wall_tint * Color(0.98, 0.94, 0.87), 0.93)
	var wall_mats := [_m_wall_main, wall_b, wall_c]
	_m_wall_dark = _tri_mat(sandstone_tex, 3.0, wall_tint * Color(0.74, 0.69, 0.63), 0.96)
	var trim_tint := Color(0.25, 0.43, 0.42) if map_variant == 1 else (Color(0.46, 0.22, 0.16) if map_variant == 2 else Color(0.36, 0.305, 0.245))
	_m_trim = _flat_mat(trim_tint, 0.9)
	_m_trim_light = _flat_mat(trim_tint.lightened(0.32), 0.88)
	_m_wood = _flat_mat(Color(0.25, 0.17, 0.10), 0.86)
	_m_wood_leaf = _flat_mat(Color(0.40, 0.26, 0.14), 0.82)
	_m_iron = _flat_mat(Color(0.13, 0.13, 0.14), 0.55, 0.55)

	var floor_mat := _tri_mat(floor_tex, 4.0, Color(1, 1, 1), 0.98)
	var outer_floor_mat := _tri_mat(floor_tex, 4.0, Color(0.88, 0.84, 0.78), 1.0)
	var crate_mat := _make_textured_mat(crate_tex, Vector3(1, 1, 1), Color(1, 1, 1), 0.86)
	var crate_frame := _flat_mat(Color(0.24, 0.17, 0.10), 0.82)

	# Ground: cobbled arena floor + endless desert apron outside for the menu camera.
	_add_box(Vector3(0, -0.15, 0), Vector3(float(GRID_W) * CELL + 2.0, 0.3, float(GRID_H) * CELL + 2.0), floor_mat, 1)
	var apron := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(280, 280)
	apron.mesh = plane
	apron.material_override = outer_floor_mat
	apron.position = Vector3(0, -0.30, 0)
	add_child(apron)

	# Walls: merged runs, caps + base skirting, taller perimeter "buildings".
	for run in _wall_runs():
		_add_wall_run(int(run[0]), int(run[1]), int(run[2]), wall_mats)

	# Navigation graph: open cells minus crate cells.
	var blocked := {}
	if map_variant == 0:
		for c in BLOCKED:
			blocked[c] = true
	else:
		for c in [Vector2i(3, 10), Vector2i(20, 10), Vector2i(18, 13), Vector2i(20, 16)]:
			blocked[c] = true
	for j in range(GRID_H):
		for i in range(GRID_W):
			if LAYOUT[j][i] == "." and not blocked.has(Vector2i(i, j)):
				_nav[Vector2i(i, j)] = {}
	for cell in _nav.keys():
		var p: Vector2i = cell
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = p + d
			if _nav.has(n):
				_nav[p][n] = 1.0

	# Cover crates on blocked cells (A site, B site, mid Xbox, long, T spawn, CT ramp).
	var crate_cells := {
		Vector2i(17, 1): [1.6, true], Vector2i(20, 2): [1.5, false], Vector2i(21, 5): [1.5, false],
		Vector2i(18, 5): [1.6, true], Vector2i(16, 3): [1.4, false],
		Vector2i(2, 3): [1.5, true], Vector2i(5, 2): [1.4, false], Vector2i(1, 6): [1.5, false],
		Vector2i(4, 7): [1.6, true], Vector2i(6, 6): [1.4, false],
		Vector2i(10, 7): [1.6, true], Vector2i(12, 9): [1.4, false],
		Vector2i(19, 10): [1.5, false], Vector2i(21, 16): [1.5, false],
		Vector2i(14, 19): [1.6, true], Vector2i(17, 18): [1.5, false],
		Vector2i(15, 3): [1.4, false],
	}
	if map_variant == 0:
		for cell in crate_cells.keys():
			var spec: Array = crate_cells[cell]
			var s := float(spec[0])
			var transformed := world_to_cell(_variant_cell_to_world(cell.x, cell.y))
			var cpos := cell_to_world(transformed.x, transformed.y) + Vector3(0, s * 0.5, 0)
			crates.append({"pos": cpos, "size": Vector3(s, s, s)})
			var body := _add_crate(cpos, Vector3(s, s, s), crate_mat, crate_frame)
	# Barrels tucked to the side of lanes (do not block cell centre lines).
	if map_variant == 0:
		var barrel_mat := _flat_mat(Color(0.20, 0.30, 0.33), 0.55, 0.35)
		var barrel_band := _flat_mat(Color(0.45, 0.46, 0.48), 0.45, 0.6)
		var barrel_spots := [
			cell_to_world(1, 3) + Vector3(1.0, 0, 1.0), cell_to_world(3, 8) + Vector3(-0.9, 0, 0.9),
			cell_to_world(6, 7) + Vector3(0.95, 0, 0.95), cell_to_world(17, 4) + Vector3(1.05, 0, 0.8),
			cell_to_world(21, 2) + Vector3(-1.0, 0, 0.9), cell_to_world(19, 6) + Vector3(1.0, 0, 0.8),
			cell_to_world(13, 6) + Vector3(0, 0, -1.05), cell_to_world(10, 4) + Vector3(-1.05, 0, 0),
			cell_to_world(21, 10) + Vector3(-1.05, 0, 0), cell_to_world(19, 17) + Vector3(-1.05, 0, 0),
			cell_to_world(8, 17) + Vector3(0, 0, 1.05), cell_to_world(2, 13) + Vector3(1.05, 0, 0),
			cell_to_world(12, 19) + Vector3(-1.05, 0, 0),
		]
		for bp in barrel_spots:
			_add_barrel(bp, barrel_mat, barrel_band)
	# Bomb sites and team spawns are laid out per map so both routes stay connected.
	if map_variant == 0:
		site_a = cell_to_world(19, 4)
		site_b = cell_to_world(4, 5)
		ct_spawns = [cell_to_world(11, 2), cell_to_world(12, 2) + Vector3(0.2, 0, 0.5), cell_to_world(10, 2) + Vector3(-0.2, 0, 0.5), cell_to_world(13, 2) + Vector3(-0.6, 0, 0.4), cell_to_world(9, 2) + Vector3(0.3, 0, 0.4), cell_to_world(11, 1) + Vector3(0.0, 0, 0.3)]
		t_spawns = [cell_to_world(11, 18) + Vector3(0.2, 0, 0.6), cell_to_world(11, 19) + Vector3(-0.4, 0, 0), cell_to_world(12, 18) + Vector3(0.5, 0, 0.6), cell_to_world(13, 18) + Vector3(0.2, 0, 0.8), cell_to_world(15, 19), cell_to_world(16, 18) + Vector3(0, 0, 0.6)]
		_add_wall_letter("A", Vector3(21.0, 4.4, boundary_z(0) + 0.06), 0.0, Color(0.80, 0.32, 0.13))
		_add_wall_letter("B", Vector3(-24.0, 4.4, boundary_z(0) + 0.06), 0.0, Color(0.80, 0.32, 0.13))
	else:
		if map_variant == 1: # Mirage-inspired: split mid and offset bombsites.
			site_a = cell_to_world(18, 3)
			site_b = cell_to_world(4, 17)
			ct_spawns = [cell_to_world(11, 2), cell_to_world(12, 2), cell_to_world(10, 2), cell_to_world(13, 2), cell_to_world(11, 1), cell_to_world(12, 1)]
		else: # Inferno-inspired: narrow lanes and a central connector.
			site_a = cell_to_world(19, 3)
			site_b = cell_to_world(4, 15)
			ct_spawns = [cell_to_world(13, 2), cell_to_world(14, 2), cell_to_world(12, 2), cell_to_world(15, 2), cell_to_world(13, 1), cell_to_world(14, 1)]
		if map_variant == 1:
			t_spawns = [cell_to_world(5, 19), cell_to_world(6, 19), cell_to_world(7, 19), cell_to_world(16, 19), cell_to_world(17, 19), cell_to_world(18, 19)]
		else:
			t_spawns = [cell_to_world(10, 19), cell_to_world(11, 19), cell_to_world(12, 19), cell_to_world(13, 19), cell_to_world(9, 19), cell_to_world(14, 19)]
	_make_site("A", site_a, Color(1.0, 0.38, 0.18))
	_make_site("B", site_b, Color(1.0, 0.38, 0.18))

	if map_variant == 0:
		_build_dust2_decor()
	else:
		_build_variant_decor()

	_build_skyline()
	CSMeshMerge.merge(self, true, 16.0)


func _build_variant_decor() -> void:
	# Each alternate layout has its own connected route grid, site positions,
	# spawn lanes, architectural palette and landmark cover.
	var is_mirage := map_variant == 1
	var accent := Color(0.28, 0.62, 0.68) if is_mirage else Color(0.72, 0.34, 0.20)
	var trim := _flat_mat(accent, 0.82)
	for site in [site_a, site_b]:
		for k in range(4):
			var angle := TAU * float(k) / 4.0
			var mark := StaticBody3D.new()
			mark.collision_layer = 0
			mark.collision_mask = 0
			mark.position = site + Vector3(cos(angle) * 4.2, 0.08, sin(angle) * 4.2)
			mark.rotation.y = -angle
			var mesh := MeshInstance3D.new()
			var bar := BoxMesh.new()
			bar.size = Vector3(0.18, 0.16, 1.5)
			mesh.mesh = bar
			mesh.material_override = trim
			mark.add_child(mesh)
			add_child(mark)
	# Low cover and landmark pillars make each variant read differently at a glance.
	var stone := _flat_mat(Color(0.62, 0.57, 0.47) if is_mirage else Color(0.42, 0.29, 0.22), 0.92)
	var cells := [Vector2i(3, 10), Vector2i(20, 10), Vector2i(7, 4), Vector2i(20, 16)]
	for c in cells:
		var p := _variant_cell_to_world(c.x, c.y)
		_add_box(p + Vector3(0, 0.85, 0), Vector3(1.0, 1.7, 1.0), stone, 1)

func _build_dust2_decor() -> void:
	# --- Choke points: real doorways with frames and wooden leaves ---
	# Mid doors: opening between mid upper and mid lower, x in [-6, 0] at z = 3.0
	_add_doorway(-3.0, 3.0, 6.0, 3.6, true, 2.0, 2, -1.0)
	# Long doors: opening between long upper and long lower, x in [24, 30] at z = 3.0
	_add_doorway(27.0, 3.0, 6.0, 3.6, true, 2.0, 2, 1.0)
	# B doors: corridor from CT spawn into B site, at x = -15.0, z in [-21, -18]
	_add_doorway(-15.0, -19.5, 3.0, 3.3, false, 1.0, 2, 1.0)
	# B window / short passage from mid into B site, at x = -15.0, z in [-9, -6]
	_add_doorway(-15.0, -7.5, 3.0, 3.5, false, 1.0, 1, 1.0, 82.0)
	# Short A (catwalk) into A site, at x = 15.0, z in [-15, -12]
	_add_doorway(15.0, -13.5, 3.0, 3.4, false, 1.0, 0)
	# Tunnel mouth opening into B site at z = -6.0, x in [-30, -24]
	_add_gate(-27.0, -6.0, 6.0, 3.5, true)

	# --- Covered passages: B tunnels and the B window lane ---
	# B tunnels (cols 2..3, rows 9..15): x in [-30, -24], z in [-6, 15]
	_add_visual_box(self, Vector3(-27.0, 3.75, 4.5), Vector3(6.6, 0.35, 21.6), _m_wall_dark)
	_add_visual_box(self, Vector3(-27.0, 3.97, 4.5), Vector3(6.9, 0.12, 21.9), _m_trim_light)
	for k in range(7):
		_add_visual_box(self, Vector3(-27.0, 3.42, -4.5 + k * 3.0), Vector3(6.3, 0.22, 0.30), _m_wood)
	_add_lantern(Vector3(-27.0, 2.95, -1.5), 1.9, 9.5)
	_add_lantern(Vector3(-27.0, 2.95, 9.0), 1.9, 9.5)

	# B window passage (cols 6..10, row 8): x in [-18, -3], z in [-9, -6]
	_add_visual_box(self, Vector3(-10.5, 3.78, -7.5), Vector3(15.4, 0.30, 3.5), _m_wall_dark)
	_add_visual_box(self, Vector3(-10.5, 3.97, -7.5), Vector3(15.7, 0.10, 3.8), _m_trim_light)
	for k in range(5):
		_add_visual_box(self, Vector3(-16.5 + k * 3.0, 3.50, -7.5), Vector3(0.26, 0.20, 3.4), _m_wood)
	_add_lantern(Vector3(-10.5, 3.12, -7.5), 1.5, 8.0)

	# --- Overhead bridges spanning the streets at wall-top height ---
	_add_bridge(Vector3(-1.5, 4.75, -12.0), Vector3(9.6, 0.55, 1.5))   # mid upper
	_add_bridge(Vector3(-3.0, 4.72, 10.5), Vector3(6.6, 0.55, 1.4))    # mid lower
	_add_bridge(Vector3(9.0, 4.75, -12.0), Vector3(1.4, 0.55, 6.6))    # catwalk
	_add_bridge(Vector3(-15.0, 4.75, 18.0), Vector3(1.4, 0.55, 6.6))   # tunnels -> T spawn
	_add_bridge(Vector3(25.5, 4.75, -3.0), Vector3(9.6, 0.55, 1.5))    # long upper
	_add_bridge(Vector3(25.5, 4.75, 18.0), Vector3(9.6, 0.55, 1.5))    # long lower

	# --- Market stall in T spawn (south wall, z = 30.0) ---
	_add_awning(30.0, 26.2, 9.2, 15.2, 3.4, 2.75, Color(0.62, 0.18, 0.14), Color(0.86, 0.80, 0.68))
	_add_visual_box(self, Vector3(12.2, 0.80, 29.0), Vector3(5.2, 0.10, 1.5), _m_wood_leaf)
	_add_visual_box(self, Vector3(12.2, 0.40, 29.0), Vector3(4.8, 0.72, 1.25), _m_wood)
	_add_visual_box(self, Vector3(10.4, 1.05, 28.9), Vector3(0.55, 0.42, 0.55), _flat_mat(Color(0.62, 0.36, 0.22), 0.9))
	_add_visual_box(self, Vector3(13.9, 1.02, 29.05), Vector3(0.62, 0.36, 0.45), _flat_mat(Color(0.30, 0.42, 0.36), 0.9))

	# --- Smaller awning by CT spawn (north wall, z = -30.0) ---
	_add_awning(-30.0, -26.6, -3.6, 2.8, 3.45, 2.85, Color(0.20, 0.36, 0.62), Color(0.86, 0.84, 0.78))

func _build_skyline() -> void:
	var mats: Array[StandardMaterial3D] = [
		_flat_mat(Color(0.72, 0.62, 0.47), 0.95),
		_flat_mat(Color(0.64, 0.55, 0.42), 0.95),
		_flat_mat(Color(0.79, 0.69, 0.53), 0.95),
		_flat_mat(Color(0.56, 0.49, 0.39), 0.95),
	]
	var dark := _flat_mat(Color(0.22, 0.20, 0.19), 0.9)
	var roof := _flat_mat(Color(0.50, 0.42, 0.33), 0.92)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var sky_root := Node3D.new()
	sky_root.name = "Skyline"
	add_child(sky_root)
	for i in range(46):
		var ang := TAU * float(i) / 46.0 + rng.randf_range(-0.04, 0.04)
		var dist := rng.randf_range(48.0, 80.0)
		var w := rng.randf_range(7.0, 15.0)
		var d := rng.randf_range(6.0, 12.0)
		var h := rng.randf_range(9.0, 24.0)
		if i % 6 == 0:
			h = rng.randf_range(26.0, 38.0)
		var pos := Vector3(cos(ang) * dist, h * 0.5 - 0.3, sin(ang) * dist)
		var mat: Material = mats[rng.randi() % mats.size()]
		_add_visual_box(sky_root, pos, Vector3(w, h, d), mat, Vector3(0, -ang + PI * 0.5, 0))
		_add_visual_box(sky_root, pos + Vector3(0, h * 0.5 + 0.25, 0), Vector3(w + 0.5, 0.5, d + 0.5), roof, Vector3(0, -ang + PI * 0.5, 0))
		if h > 11.0 and i % 3 != 0:
			var floors := int((h - 3.0) / 2.8)
			for f in range(floors):
				var wy := -h * 0.5 + 2.4 + f * 2.8
				var off := dist - d * 0.5 - 0.035
				var wpos := Vector3(cos(ang) * off, h * 0.5 - 0.3 + wy, sin(ang) * off)
				_add_visual_box(sky_root, wpos, Vector3(w * 0.64, 0.55, 0.06), dark, Vector3(0, -ang + PI * 0.5, 0))

func _make_site(letter: String, center: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.20)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.35
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var zone := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.4, 6.4)
	zone.mesh = plane
	zone.material_override = mat
	zone.position = center + Vector3(0, 0.018, 0)
	add_child(zone)

	# corner brackets
	var bracket_mat := StandardMaterial3D.new()
	bracket_mat.albedo_color = color
	bracket_mat.emission_enabled = true
	bracket_mat.emission = color
	bracket_mat.emission_energy_multiplier = 1.6
	bracket_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var half := 3.2
	var arm := 0.95
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_visual_box(self, center + Vector3(sx * half, 0.035, sz * (half - arm * 0.5)), Vector3(0.09, 0.02, arm), bracket_mat)
			_add_visual_box(self, center + Vector3(sx * (half - arm * 0.5), 0.035, sz * half), Vector3(arm, 0.02, 0.09), bracket_mat)

	var lbl := Label3D.new()
	lbl.text = letter
	lbl.font_size = 128
	lbl.pixel_size = 0.012
	lbl.modulate = color
	lbl.outline_size = 18
	lbl.outline_modulate = Color(0.08, 0.05, 0.03, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = center + Vector3(0, 2.9, 0)
	add_child(lbl)

# ---------- Navigation ----------

func nearest_open_cell(p: Vector3) -> Vector2i:
	var c := world_to_cell(p)
	if _nav.has(c):
		return c
	var best := c
	var best_d := INF
	for cell in _nav.keys():
		var d := cell_to_world(cell.x, cell.y).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = cell
	return best

func find_path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var start := nearest_open_cell(from)
	var goal := nearest_open_cell(to)
	var result: Array[Vector3] = []
	if start == goal:
		result.append(cell_to_world(goal.x, goal.y))
		result.append(Vector3(to.x, 0, to.z))
		return result
	var open: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: float((goal - start).abs().x + (goal - start).abs().y)}
	while not open.is_empty():
		var current := open[0]
		var best_idx := 0
		for k in range(1, open.size()):
			if f_score.get(open[k], INF) < f_score.get(current, INF):
				current = open[k]
				best_idx = k
		open.remove_at(best_idx)
		if current == goal:
			var chain: Array[Vector2i] = []
			var c := current
			while came_from.has(c):
				chain.push_front(c)
				c = came_from[c]
			chain.push_front(start)
			for step in chain:
				result.append(cell_to_world(step.x, step.y))
			result.append(Vector3(to.x, 0.0, to.z))
			return result
		for n in _nav.get(current, {}).keys():
			var tentative: float = g_score.get(current, INF) + 1.0
			if tentative < g_score.get(n, INF):
				came_from[n] = current
				g_score[n] = tentative
				f_score[n] = tentative + float(abs(goal.x - n.x) + abs(goal.y - n.y))
				if not open.has(n):
					open.append(n)
	result.append(Vector3(to.x, 0.0, to.z))
	return result

func line_of_sight(a: Vector3, b: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return not space.intersect_ray(q).has("position")
