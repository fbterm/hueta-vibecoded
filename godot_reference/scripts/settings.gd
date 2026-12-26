class_name CSSettings
extends RefCounted
## Global graphics / performance settings shared by desktop, web and mobile builds.
## Saved to user://settings.cfg and applied at runtime by CSGame.apply_graphics_settings().
## Uses static state so headless tools (--script tests) can read it without autoloads.

const CONFIG_PATH := "user://settings.cfg"
static var _loaded: bool = false

## Quality presets. "msaa" uses Viewport.MSAA_* values (0 = off, 1 = 2x, 2 = 4x).
const PRESETS := {
	"low": {
		"render_scale": 0.5, "shadows": false, "shadow_distance": 40.0, "msaa": 0,
		"fog": false, "effects": false, "fps_limit": 60, "aniso": false,
	},
	"medium": {
		"render_scale": 0.75, "shadows": true, "shadow_distance": 55.0, "msaa": 0,
		"fog": true, "effects": true, "fps_limit": 60, "aniso": true,
	},
	"high": {
		"render_scale": 1.0, "shadows": true, "shadow_distance": 100.0, "msaa": 2,
		"fog": true, "effects": true, "fps_limit": 0, "aniso": true,
	},
}
const PRESET_ORDER := ["low", "medium", "high"]
const RENDER_SCALE_MIN := 0.5
const RENDER_SCALE_MAX := 1.0
const RENDER_SCALE_STEP := 0.05
const FPS_OPTIONS := [30, 60, 0]

static var preset := "high"
static var render_scale := 1.0
static var shadows := true
static var shadow_distance := 100.0
static var msaa := 2
static var fog := true
static var effects := true
static var fps_limit := 0
static var aniso := true


static func is_web() -> bool:
	return OS.has_feature("web")


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


static func default_preset() -> String:
	# Web and mobile start on a light profile so the first launch is smooth;
	# desktop keeps the full-quality look. The player can change it in Settings.
	if is_web():
		return "low"
	if is_mobile():
		return "medium"
	return "high"


static func ensure_loaded() -> void:
	if _loaded:
		return
	load_settings()


static func load_settings() -> void:
	_loaded = true
	apply_preset(default_preset(), false)
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	preset = str(cfg.get_value("graphics", "preset", preset))
	if PRESETS.has(preset):
		apply_preset(preset, false)
	preset = str(cfg.get_value("graphics", "preset", preset))
	render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), RENDER_SCALE_MIN, RENDER_SCALE_MAX)
	shadows = bool(cfg.get_value("graphics", "shadows", shadows))
	shadow_distance = float(cfg.get_value("graphics", "shadow_distance", shadow_distance))
	msaa = clampi(int(cfg.get_value("graphics", "msaa", msaa)), 0, 2)
	fog = bool(cfg.get_value("graphics", "fog", fog))
	effects = bool(cfg.get_value("graphics", "effects", effects))
	fps_limit = int(cfg.get_value("graphics", "fps_limit", fps_limit))
	aniso = bool(cfg.get_value("graphics", "aniso", aniso))


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", preset)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "shadows", shadows)
	cfg.set_value("graphics", "shadow_distance", shadow_distance)
	cfg.set_value("graphics", "msaa", msaa)
	cfg.set_value("graphics", "fog", fog)
	cfg.set_value("graphics", "effects", effects)
	cfg.set_value("graphics", "fps_limit", fps_limit)
	cfg.set_value("graphics", "aniso", aniso)
	cfg.save(CONFIG_PATH)


static func apply_preset(p: String, emit: bool = true) -> void:
	if not PRESETS.has(p):
		p = default_preset()
	preset = p
	var d: Dictionary = PRESETS[p]
	render_scale = float(d["render_scale"])
	shadows = bool(d["shadows"])
	shadow_distance = float(d["shadow_distance"])
	msaa = int(d["msaa"])
	fog = bool(d["fog"])
	effects = bool(d["effects"])
	fps_limit = int(d["fps_limit"])
	aniso = bool(d["aniso"])
	if emit:
		_finish_change()


static func mark_custom() -> void:
	preset = "custom"


static func _finish_change() -> void:
	save_settings()


static func set_render_scale(v: float) -> void:
	render_scale = clampf(snappedf(v, RENDER_SCALE_STEP), RENDER_SCALE_MIN, RENDER_SCALE_MAX)
	mark_custom()
	_finish_change()


static func step_render_scale(dir: int) -> void:
	set_render_scale(render_scale + RENDER_SCALE_STEP * dir)


static func set_shadows(v: bool) -> void:
	shadows = v
	mark_custom()
	_finish_change()


static func set_msaa(v: int) -> void:
	msaa = clampi(v, 0, 2)
	mark_custom()
	_finish_change()


static func cycle_msaa() -> void:
	set_msaa((msaa + 1) % 3)


static func set_fog(v: bool) -> void:
	fog = v
	mark_custom()
	_finish_change()


static func set_effects(v: bool) -> void:
	effects = v
	mark_custom()
	_finish_change()


static func cycle_fps() -> void:
	var idx := FPS_OPTIONS.find(fps_limit)
	fps_limit = int(FPS_OPTIONS[(idx + 1) % FPS_OPTIONS.size()])
	mark_custom()
	_finish_change()


static func set_aniso(v: bool) -> void:
	aniso = v
	mark_custom()
	_finish_change()


static func preset_label() -> String:
	if PRESETS.has(preset):
		return preset.to_upper()
	return "CUSTOM"


static func msaa_label() -> String:
	match msaa:
		1: return "2X"
		2: return "4X"
	return "OFF"


static func fps_label() -> String:
	if fps_limit <= 0:
		return "UNLIMITED"
	return str(fps_limit)
