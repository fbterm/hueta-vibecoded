class_name CSHud
extends CanvasLayer
## CS2-inspired HUD: translucent gradients, SVG icons, fullscreen clickable buy menu,
## flat radar / scoreboard / banners and a minimal first-person crosshair.

const Icons := preload("res://scripts/icons.gd")

const C_TEXT := Color(0.96, 0.97, 0.98)
const C_DIM := Color(0.66, 0.71, 0.77)
const C_AMBER := Color(1.0, 0.80, 0.42)
const C_GOLD := Color(1.0, 0.80, 0.42)
const C_CT := Color(0.42, 0.71, 0.99)
const C_T := Color(1.0, 0.66, 0.36)
const C_GREEN := Color(0.55, 0.95, 0.62)
const C_MONEY := Color(0.60, 0.97, 0.66)
const C_RED := Color(1.0, 0.36, 0.32)
const C_DARK := Color(0.03, 0.036, 0.046)

const BUY_IDS := ["usp", "glock", "deagle", "kevlar", "helmet", "mp9", "ak47", "m4", "awp", "grenade"]
const BUY_KEYS := {"usp": "1", "glock": "2", "deagle": "3", "mp9": "4", "ak47": "5", "m4": "6", "awp": "7", "kevlar": "8", "helmet": "9", "grenade": "0"}
const BUY_NAMES := {"kevlar": "Kevlar Vest", "helmet": "Kevlar + Helmet", "grenade": "HE Grenade"}
const BUY_PRICES := {"kevlar": 650, "helmet": 1000, "grenade": 300}
const BUY_ICONS := {"usp": "usp", "glock": "glock", "deagle": "deagle", "mp9": "mp9", "ak47": "ak47", "m4": "m4", "awp": "awp", "kevlar": "kevlar", "helmet": "helmet", "grenade": "grenade"}

# Touch control layout (virtual 1920x1080 canvas, anchored to screen edges).
const TOUCH_JOY_R := 124.0
const TOUCH_JOY_TRAVEL := 78.0
const TOUCH_R_FIRE := 106.0
const TOUCH_R_SCOPE := 62.0
const TOUCH_R_RELOAD := 58.0
const TOUCH_R_JUMP := 56.0
const TOUCH_R_CROUCH := 52.0
const TOUCH_R_SWAP := 54.0
const TOUCH_R_GRENADE := 54.0
const TOUCH_R_USE := 62.0
const TOUCH_R_PAUSE := 34.0
const TOUCH_R_SCORE := 30.0

var game: Node = null
var overlay: Control = null
var _c: Control = null
var _sz: Vector2 = Vector2.ZERO
var _mouse_pos: Vector2 = Vector2.ZERO
var _buttons: Array[Dictionary] = []
var _vignette: ImageTexture = null
var _scope_mask: ImageTexture = null

# touch input state
var _finger_action: Dictionary = {}
var _touch_move_id: int = -1
var _touch_look_id: int = -1
var _touch_fire_id: int = -1
var _touch_use_id: int = -1
var _touch_joy_base: Vector2 = Vector2.ZERO
var _touch_joy_vec: Vector2 = Vector2.ZERO
var _touch_look_last: Vector2 = Vector2.ZERO
var _touch_hint_rect: Rect2 = Rect2()
var _touch_hint_kind: String = ""

var font_regular: SystemFont
var font_bold: SystemFont
var font_mono: SystemFont

# state
var hitmarker_timer: float = 0.0
var hitmarker_head: bool = false
var hitmarker_kill: bool = false
var hurt_flash: float = 0.0
var damage_dirs: Array[Dictionary] = []
var banner_timer: float = 0.0
var banner_duration: float = 1.0
var banner_title: String = ""
var banner_sub: String = ""
var banner_color: Color = C_AMBER
var killfeed_items: Array[Dictionary] = []
var buy_visible: bool = false
var score_visible: bool = false
var settings_visible: bool = false
var start_visible: bool = true
var death_visible: bool = false
var pause_visible: bool = false
var end_visible: bool = false
var end_winner: int = -1

func _make_font(names: Array, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.allow_system_fallback = true
	return f

func _make_vignette() -> ImageTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.50, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	return ImageTexture.create_from_image(gt.get_image())

func _make_scope_mask() -> ImageTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.90, 0.935, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1), Color(0, 0, 0, 1)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 512
	gt.height = 512
	return ImageTexture.create_from_image(gt.get_image())

func setup(g: Node) -> void:
	game = g
	layer = 10
	font_regular = _make_font(["Inter", "Roboto", "Noto Sans", "DejaVu Sans", "Liberation Sans", "sans-serif"], 500)
	font_bold = _make_font(["Inter", "Roboto", "Noto Sans", "DejaVu Sans", "Liberation Sans", "sans-serif"], 800)
	font_mono = _make_font(["JetBrains Mono", "DejaVu Sans Mono", "Liberation Mono", "monospace"], 700)
	_vignette = _make_vignette()
	_scope_mask = _make_scope_mask()
	overlay = Control.new()
	overlay.name = "Overlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay.bind(overlay))

# ---------- Input ----------

func _input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and settings_visible:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_settings()
		return
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed:
			_touch_press(event.index, event.position)
		else:
			_touch_release(event.index, event.position)
		return
	if event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		_touch_drag(event)
		return
	if event is InputEventMouseMotion:
		_mouse_pos = event.position
		if start_visible or pause_visible or settings_visible or end_visible or buy_visible or score_visible:
			_queue_redraw()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var pos: Vector2 = event.position
		if buy_visible:
			get_viewport().set_input_as_handled()
			for b in _buttons:
				if String(b["id"]) == "close_buy" and (b["rect"] as Rect2).has_point(pos):
					_activate("close_buy")
					return
			var bid := _buy_id_at(pos)
			if bid != "":
				_try_buy(bid)
			return
		for b in _buttons:
			if bool(b.get("enabled", true)) and (b["rect"] as Rect2).has_point(pos):
				get_viewport().set_input_as_handled()
				_activate(String(b["id"]))
				return
		return
	if event is InputEventKey and event.pressed and not event.echo and buy_visible:
		var id := _buy_key_to_id(event.keycode)
		if id != "":
			get_viewport().set_input_as_handled()
			_try_buy(id)

func _queue_redraw() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_redraw()

func open_settings() -> void:
	settings_visible = true
	reset_touch_controls()
	_queue_redraw()

func close_settings() -> void:
	settings_visible = false
	reset_touch_controls()
	_queue_redraw()

func _settings_apply() -> void:
	if game != null and game.has_method("apply_graphics_settings"):
		game.apply_graphics_settings()
	_queue_redraw()

func _buy_key_to_id(kc: int) -> String:
	match kc:
		KEY_1: return "usp"
		KEY_2: return "glock"
		KEY_3: return "deagle"
		KEY_4: return "mp9"
		KEY_5: return "ak47"
		KEY_6: return "m4"
		KEY_7: return "awp"
		KEY_8: return "kevlar"
		KEY_9: return "helmet"
		KEY_0: return "grenade"
	return ""

func _activate(id: String) -> void:
	match id:
		"play_ct": game.start_match(0)
		"play_t": game.start_match(1)
		"quit": get_tree().quit()
		"resume": game.toggle_pause()
		"restart": game.restart_match()
		"menu": game.go_to_menu()
		"again": game.restart_match()
		"close_buy":
			game.buy_open = false
			set_buy_open(false)
		"settings":
			open_settings()
		"settings_back":
			close_settings()
		"settings_defaults":
			CSSettings.apply_preset(CSSettings.default_preset())
			_settings_apply()
		"preset_low":
			CSSettings.apply_preset("low")
			_settings_apply()
		"preset_medium":
			CSSettings.apply_preset("medium")
			_settings_apply()
		"preset_high":
			CSSettings.apply_preset("high")
			_settings_apply()
		"scale_down":
			CSSettings.step_render_scale(-1)
			_settings_apply()
		"scale_up":
			CSSettings.step_render_scale(1)
			_settings_apply()
		"toggle_shadows":
			CSSettings.set_shadows(not CSSettings.shadows)
			_settings_apply()
		"cycle_msaa":
			CSSettings.cycle_msaa()
			_settings_apply()
		"toggle_fog":
			CSSettings.set_fog(not CSSettings.fog)
			_settings_apply()
		"toggle_effects":
			CSSettings.set_effects(not CSSettings.effects)
			_settings_apply()
		"cycle_fps":
			CSSettings.cycle_fps()
			_settings_apply()
		"toggle_aniso":
			CSSettings.set_aniso(not CSSettings.aniso)
			_settings_apply()
		"toggle_fullscreen":
			if game != null and game.has_method("toggle_fullscreen"):
				game.toggle_fullscreen()
			_queue_redraw()

# Buy helpers

func _item_price(id: String) -> int:
	if BUY_PRICES.has(id):
		return int(BUY_PRICES[id])
	return int(CSWeapons.get_def(id)["price"])

func _item_name(id: String) -> String:
	if BUY_NAMES.has(id):
		return String(BUY_NAMES[id])
	return String(CSWeapons.get_def(id)["name"])

func _item_owned(id: String) -> bool:
	var p: CSActor = game.player if game != null else null
	if p == null:
		return false
	match id:
		"kevlar": return p.armor >= 100
		"helmet": return p.helmet
		"grenade": return p.grenades >= 2
		_:
			return id == p.primary or id == p.secondary

func _item_can_buy(id: String) -> bool:
	var p: CSActor = game.player if game != null else null
	if p == null or not p.alive or _item_owned(id):
		return false
	if not game.can_buy(p):
		return false
	return p.money >= _item_price(id)

func _try_buy(id: String) -> bool:
	if game == null or not buy_visible or not _item_can_buy(id):
		return false
	return bool(game.player.buy(id))

func _buy_tile_rect(i: int) -> Rect2:
	var cols := 5
	var w := 316.0
	var h := 280.0
	var gx := 22.0
	var gy := 26.0
	var x0: float = (_sz.x - (cols * w + (cols - 1) * gx)) * 0.5
	var y0 := 232.0
	var col := i % cols
	var row := int(floor(float(i) / float(cols)))
	return Rect2(x0 + col * (w + gx), y0 + row * (h + gy), w, h)

func _buy_id_at(pos: Vector2) -> String:
	for i in range(BUY_IDS.size()):
		if _buy_tile_rect(i).has_point(pos):
			return String(BUY_IDS[i])
	return ""

# ---------- Public API ----------

func _touch_active() -> bool:
	return game != null and game.has_method("is_touch_ui") and bool(game.is_touch_ui())

func reset_touch_controls() -> void:
	## Drop every held virtual finger/fire/use state. Called when overlays open or a round resets.
	_finger_action.clear()
	_touch_move_id = -1
	_touch_look_id = -1
	_touch_fire_id = -1
	_touch_use_id = -1
	_touch_joy_base = Vector2.ZERO
	_touch_joy_vec = Vector2.ZERO
	_touch_look_last = Vector2.ZERO
	if game != null and game.player != null and is_instance_valid(game.player) and game.player.has_method("clear_touch_input"):
		game.player.clear_touch_input()

func show_start(v: bool) -> void:
	start_visible = v
	if v:
		settings_visible = false
		reset_touch_controls()
		buy_visible = false
		score_visible = false
		pause_visible = false
		death_visible = false
		end_visible = false
		banner_timer = 0.0
		killfeed_items.clear()
	_queue_redraw()

func set_buy_open(v: bool) -> void:
	buy_visible = v
	if v:
		reset_touch_controls()
	_queue_redraw()
	if game != null and game.has_method("set_pointer_captured"):
		var capture: bool = (not v) and (not bool(game.paused)) and String(game.get_state_name()) in ["buy", "live", "round_end"]
		game.set_pointer_captured(capture)
	elif v:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif game != null and not bool(game.paused) and String(game.get_state_name()) in ["buy", "live", "round_end"]:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_scoreboard(v: bool) -> void:
	score_visible = v
	if game != null and "score_open" in game:
		game.score_open = v
	_queue_redraw()

func set_pause(v: bool) -> void:
	pause_visible = v
	if v:
		reset_touch_controls()
	else:
		settings_visible = false
	_queue_redraw()

func set_death(v: bool) -> void:
	death_visible = v
	if v:
		reset_touch_controls()
	else:
		damage_dirs.clear()
	_queue_redraw()

func show_match_end(winner: int) -> void:
	reset_touch_controls()
	end_winner = winner
	end_visible = true
	pause_visible = false
	_queue_redraw()

func hide_match_end() -> void:
	end_visible = false
	_queue_redraw()

func show_banner(title: String, sub: String, duration: float = 3.0, color: Color = C_AMBER) -> void:
	banner_title = title
	banner_sub = sub
	banner_color = color
	banner_duration = maxf(0.15, duration)
	banner_timer = banner_duration

func show_hitmarker(head: bool, kill: bool = false) -> void:
	hitmarker_head = head
	hitmarker_kill = kill
	hitmarker_timer = 0.34 if kill else 0.17

func on_hurt(from: Vector3 = Vector3.ZERO) -> void:
	hurt_flash = 0.45
	if from != Vector3.ZERO:
		damage_dirs.append({"from": from, "ttl": 1.4})

func add_killfeed(killer: String, victim: String, weapon: String, headshot: bool, killer_team: int = -1, victim_team: int = -1) -> void:
	killfeed_items.append({
		"killer": killer, "victim": victim, "weapon": weapon, "headshot": headshot,
		"kteam": killer_team, "vteam": victim_team, "ttl": 6.0
	})
	while killfeed_items.size() > 5:
		killfeed_items.pop_front()

const REDRAW_INTERVAL := 1.0 / 30.0
var _redraw_accum: float = 0.0

func update(delta: float) -> void:
	hitmarker_timer = maxf(0.0, hitmarker_timer - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	for i in range(damage_dirs.size() - 1, -1, -1):
		damage_dirs[i]["ttl"] = float(damage_dirs[i]["ttl"]) - delta
		if float(damage_dirs[i]["ttl"]) <= 0.0:
			damage_dirs.remove_at(i)
	if banner_timer > 0.0:
		banner_timer = maxf(0.0, banner_timer - delta)
	for i in range(killfeed_items.size() - 1, -1, -1):
		killfeed_items[i]["ttl"] = float(killfeed_items[i]["ttl"]) - delta
		if float(killfeed_items[i]["ttl"]) <= 0.0:
			killfeed_items.remove_at(i)
	var static_screen: bool = settings_visible or start_visible or (pause_visible and not end_visible)
	if not static_screen:
		# Rebuilding the whole canvas HUD in GDScript every frame is the main CPU cost
		# on phones (especially GL Compatibility, which renders on the main thread).
		# The HUD does not need 60+ Hz: throttle it and let the 3D view run at full FPS.
		_redraw_accum += delta
		if _redraw_accum >= REDRAW_INTERVAL:
			_redraw_accum = 0.0
			_queue_redraw()

# ---------- Drawing helpers ----------

func _grad(rect: Rect2, top: Color, bottom: Color) -> void:
	var p := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	_c.draw_polygon(p, PackedColorArray([top, top, bottom, bottom]))

func _frame(rect: Rect2, color: Color, width: float = 1.0) -> void:
	_c.draw_rect(rect, color, false, width)

func _glass(rect: Rect2, accent: Color = Color(0, 0, 0, 0), strength: float = 1.0) -> void:
	_grad(rect, Color(0.075, 0.09, 0.112, 0.72 * strength), Color(0.022, 0.028, 0.038, 0.44 * strength))
	_frame(rect, Color(1, 1, 1, 0.10), 1.0)
	if accent.a > 0.0:
		_c.draw_rect(Rect2(rect.position, Vector2(4.0, rect.size.y)), accent)

func _tw(f: Font, text: String, size: int) -> float:
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func _text(pos: Vector2, text: String, size: int, color: Color, font: Font = null, outline: int = 0, ocol: Color = Color(0, 0, 0, 0.65)) -> void:
	var f: Font = font if font != null else font_regular
	if outline > 0:
		_c.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, ocol)
	_c.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _text_c(rect: Rect2, text: String, size: int, color: Color, font: Font = null, outline: int = 0) -> void:
	var f: Font = font if font != null else font_regular
	var w := _tw(f, text, size)
	var asc := f.get_ascent(size)
	var desc := f.get_descent(size)
	var pos := Vector2(rect.position.x + (rect.size.x - w) * 0.5, rect.position.y + (rect.size.y - asc - desc) * 0.5 + asc)
	_text(pos, text, size, color, f, outline)

func _text_r(rect: Rect2, text: String, size: int, color: Color, font: Font = null, outline: int = 0) -> void:
	var f: Font = font if font != null else font_regular
	var w := _tw(f, text, size)
	var asc := f.get_ascent(size)
	var desc := f.get_descent(size)
	var pos := Vector2(rect.end.x - w, rect.position.y + (rect.size.y - asc - desc) * 0.5 + asc)
	_text(pos, text, size, color, f, outline)

func _icon(icon_name: String, rect: Rect2, color: Color = Color.WHITE) -> void:
	var tex: Texture2D = Icons.icon(icon_name)
	if tex != null:
		_c.draw_texture_rect(tex, rect, false, color)

func _keycap(pos: Vector2, text: String, size: int = 14, accent: Color = C_TEXT) -> float:
	var f: Font = font_bold
	var tw := _tw(f, text, size)
	var w: float = maxf(30.0, tw + 18.0)
	var r := Rect2(pos.x, pos.y, w, 28.0)
	_grad(r, Color(0.16, 0.18, 0.22, 0.92), Color(0.06, 0.07, 0.09, 0.92))
	_frame(r, Color(1, 1, 1, 0.18), 1.0)
	_c.draw_rect(Rect2(r.position, Vector2(w, 2.0)), Color(1, 1, 1, 0.10))
	_text_c(r, text, size, accent, f)
	return w

func _button(id: String, rect: Rect2, label: String, icon_name: String, accent: Color, enabled: bool = true) -> void:
	var hover: bool = enabled and rect.has_point(_mouse_pos)
	var top := Color(0.10, 0.12, 0.15, 0.86)
	var bot := Color(0.03, 0.04, 0.052, 0.80)
	if hover:
		top = Color(accent.r * 0.38, accent.g * 0.38, accent.b * 0.38, 0.92)
		bot = Color(accent.r * 0.12, accent.g * 0.12, accent.b * 0.12, 0.88)
	_grad(rect, top, bot)
	_frame(rect, Color(accent.r, accent.g, accent.b, 0.92 if hover else 0.42), 1.6 if hover else 1.0)
	_c.draw_rect(Rect2(rect.position, Vector2(4.0, rect.size.y)), accent)
	var f: Font = font_bold
	var icon_col: Color = accent if enabled else Color(0.5, 0.54, 0.58, 0.6)
	_icon(icon_name, Rect2(rect.position.x + 26.0, rect.position.y + (rect.size.y - 32.0) * 0.5, 32.0, 32.0), icon_col)
	_text(Vector2(rect.position.x + 76.0, rect.position.y + (rect.size.y + f.get_ascent(28) - f.get_descent(28)) * 0.5 - 2.0), label, 28, C_TEXT if enabled else C_DIM, f)
	_buttons.append({"id": id, "rect": rect, "enabled": enabled})

# ---------- Touch controls (mobile builds) ----------

func _touch_joy_rest() -> Vector2:
	return Vector2(200.0, _sz.y - 255.0)

func _touch_fire_pos() -> Vector2:
	return Vector2(_sz.x - 150.0, _sz.y - 235.0)

func _touch_scope_pos() -> Vector2:
	return Vector2(_sz.x - 360.0, _sz.y - 390.0)

func _touch_reload_pos() -> Vector2:
	return Vector2(_sz.x - 385.0, _sz.y - 185.0)

func _touch_jump_pos() -> Vector2:
	return Vector2(_sz.x - 255.0, _sz.y - 82.0)

func _touch_crouch_pos() -> Vector2:
	return Vector2(_sz.x - 105.0, _sz.y - 68.0)

func _touch_swap_pos() -> Vector2:
	return Vector2(_sz.x - 525.0, _sz.y - 255.0)

func _touch_grenade_pos() -> Vector2:
	return Vector2(_sz.x - 520.0, _sz.y - 82.0)

func _touch_use_pos() -> Vector2:
	return Vector2(_sz.x - 490.0, _sz.y - 455.0)

func _touch_pause_pos() -> Vector2:
	return Vector2(_sz.x - 554.0, 58.0)

func _touch_score_pos() -> Vector2:
	return Vector2(_sz.x - 554.0, 134.0)

func _hit_circle(pos: Vector2, center: Vector2, radius: float) -> bool:
	return pos.distance_to(center) <= radius + 5.0

func _touch_use_action() -> String:
	if game == null or game.player == null or not is_instance_valid(game.player) or not game.player.alive:
		return ""
	if not game.has_method("get_interact_action"):
		return ""
	return String(game.get_interact_action(game.player))

func _touch_hit_action(pos: Vector2) -> String:
	if _hit_circle(pos, _touch_fire_pos(), TOUCH_R_FIRE):
		return "fire"
	if _touch_use_action() != "" and _hit_circle(pos, _touch_use_pos(), TOUCH_R_USE):
		return "use"
	if _hit_circle(pos, _touch_scope_pos(), TOUCH_R_SCOPE):
		return "scope"
	if _hit_circle(pos, _touch_reload_pos(), TOUCH_R_RELOAD):
		return "reload"
	if _hit_circle(pos, _touch_jump_pos(), TOUCH_R_JUMP):
		return "jump"
	if _hit_circle(pos, _touch_crouch_pos(), TOUCH_R_CROUCH):
		return "crouch"
	if _hit_circle(pos, _touch_swap_pos(), TOUCH_R_SWAP):
		return "swap"
	if _hit_circle(pos, _touch_grenade_pos(), TOUCH_R_GRENADE):
		return "grenade"
	return ""

func _open_buy_from_touch() -> void:
	if game == null or game.player == null:
		return
	if game.can_buy(game.player):
		game.buy_open = true
		set_buy_open(true)
		if game.has_method("sfx"):
			game.sfx("beep", 0.45)
	else:
		show_banner("BUY TIME OVER", "You can only buy during the first 20 seconds.", 1.6, Color(1, 0.5, 0.3))

func _touch_start_action(index: int, act: String) -> void:
	var pl: CSPlayer = game.player
	_finger_action[index] = act
	match act:
		"fire":
			if _touch_fire_id != -1:
				return
			_touch_fire_id = index
			pl.set_touch_fire(true)
		"use":
			if _touch_use_id != -1:
				return
			_touch_use_id = index
			pl.touch_use = true
		"scope":
			pl.touch_toggle_scope()
		"reload":
			pl.touch_reload()
		"jump":
			pl.touch_jump()
		"crouch":
			pl.toggle_touch_crouch()
		"swap":
			pl.touch_cycle_weapon()
		"grenade":
			pl.touch_throw_grenade()

func _touch_press(index: int, pos: Vector2) -> void:
	_mouse_pos = pos
	if score_visible:
		set_scoreboard(false)
		return
	if buy_visible:
		for b in _buttons:
			if String(b["id"]) == "close_buy" and (b["rect"] as Rect2).has_point(pos):
				_activate("close_buy")
				return
		var bid := _buy_id_at(pos)
		if bid != "":
			_try_buy(bid)
		return
	if start_visible or pause_visible or end_visible or settings_visible:
		for b in _buttons:
			if bool(b.get("enabled", true)) and (b["rect"] as Rect2).has_point(pos):
				_activate(String(b["id"]))
				return
		return
	if not _touch_active():
		return
	if _hit_circle(pos, _touch_pause_pos(), TOUCH_R_PAUSE):
		_finger_action[index] = "tap"
		game.toggle_pause()
		return
	if _hit_circle(pos, _touch_score_pos(), TOUCH_R_SCORE):
		_finger_action[index] = "tap"
		set_scoreboard(true)
		return
	var pl: CSPlayer = game.player
	var st := String(game.get_state_name())
	if pl == null or not pl.alive or not st in ["buy", "live"]:
		return
	if _touch_hint_kind == "buy" and _touch_hint_rect.has_point(pos):
		_finger_action[index] = "tap"
		_open_buy_from_touch()
		return
	var act := _touch_hit_action(pos)
	if act != "":
		_touch_start_action(index, act)
		return
	if pos.x < _sz.x * 0.42 and pos.y > _sz.y * 0.42:
		_touch_move_id = index
		_finger_action[index] = "move"
		_touch_joy_base = pos
		_touch_joy_vec = Vector2.ZERO
		pl.set_touch_move(Vector2.ZERO)
		return
	_touch_look_id = index
	_finger_action[index] = "look"
	_touch_look_last = pos

func _touch_drag(d: InputEventScreenDrag) -> void:
	if d.index == _touch_move_id:
		if game == null or game.player == null:
			return
		var delta: Vector2 = d.position - _touch_joy_base
		var v: Vector2 = delta / TOUCH_JOY_TRAVEL
		if v.length() > 1.0:
			v = v.normalized()
		_touch_joy_vec = v
		if v.length() < 0.10:
			v = Vector2.ZERO
		var pl: CSPlayer = game.player
		pl.set_touch_move(v)
	elif d.index == _touch_look_id:
		var rel: Vector2 = d.position - _touch_look_last
		_touch_look_last = d.position
		if game != null and game.player != null and is_instance_valid(game.player) and game.player.has_method("apply_touch_look"):
			var pl2: CSPlayer = game.player
			pl2.apply_touch_look(rel)

func _touch_release(index: int, _pos: Vector2) -> void:
	var act := String(_finger_action.get(index, ""))
	_finger_action.erase(index)
	match act:
		"move":
			if _touch_move_id == index:
				_touch_move_id = -1
				_touch_joy_vec = Vector2.ZERO
				if game != null and game.player != null and is_instance_valid(game.player) and game.player.has_method("set_touch_move"):
					var pl: CSPlayer = game.player
					pl.set_touch_move(Vector2.ZERO)
		"look":
			if _touch_look_id == index:
				_touch_look_id = -1
		"fire":
			if _touch_fire_id == index:
				_touch_fire_id = -1
				if game != null and game.player != null and is_instance_valid(game.player) and game.player.has_method("set_touch_fire"):
					var pl2: CSPlayer = game.player
					pl2.set_touch_fire(false)
		"use":
			if _touch_use_id == index:
				_touch_use_id = -1
				if game != null and game.player != null and is_instance_valid(game.player):
					var pl3: CSPlayer = game.player
					pl3.touch_use = false

func _touch_btn(pos: Vector2, radius: float, icon_name: String, label: String, accent: Color, enabled: bool = true, active: bool = false, progress: float = -1.0, badge: String = "") -> void:
	var fill := Color(0.055, 0.072, 0.095, 0.56)
	var ring := Color(accent.r, accent.g, accent.b, 0.55)
	if active:
		fill = Color(accent.r * 0.32, accent.g * 0.32, accent.b * 0.32, 0.84)
		ring = Color(accent.r, accent.g, accent.b, 0.98)
	elif not enabled:
		fill = Color(0.05, 0.06, 0.075, 0.30)
		ring = Color(0.65, 0.70, 0.76, 0.18)
	_c.draw_circle(pos + Vector2(0.0, 5.0), radius + 4.0, Color(0, 0, 0, 0.32))
	if active:
		_c.draw_circle(pos, radius + 8.0, Color(accent.r, accent.g, accent.b, 0.17))
	_c.draw_circle(pos, radius, fill)
	_c.draw_arc(pos, radius, 0.0, TAU, 64, ring, 4.5 if active else 3.0, true)
	_c.draw_arc(pos, radius - 7.0, PI * 1.08, PI * 1.62, 20, Color(1, 1, 1, 0.16 if enabled else 0.05), 2.0, true)
	if progress >= 0.0:
		_c.draw_arc(pos, radius + 5.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 48, accent, 6.0, true)
	var big: bool = radius > 95.0
	var icol: Color = Color(1, 1, 1, 0.96) if enabled else Color(1, 1, 1, 0.30)
	var isize: float = 64.0 if big else 40.0
	var iy: float = -10.0 if big else -8.0
	if label == "":
		isize = minf(38.0, radius * 1.15)
		iy = 0.0
	_icon(icon_name, Rect2(pos.x - isize * 0.5, pos.y + iy - isize * 0.5, isize, isize), icol)
	if label != "":
		var fs: int = 17 if big else 13
		var ly: float = radius - (34.0 if big else 28.0)
		_text_c(Rect2(pos.x - radius, pos.y + ly, radius * 2.0, 22.0), label, fs, Color(1, 1, 1, 0.96) if enabled else Color(1, 1, 1, 0.36), font_bold)
	if badge != "":
		var bc: Vector2 = pos + Vector2(radius * 0.66, -radius * 0.66)
		_c.draw_circle(bc, 17.0, Color(0.04, 0.05, 0.065, 0.96))
		_c.draw_arc(bc, 17.0, 0.0, TAU, 24, accent, 2.0, true)
		_text_c(Rect2(bc.x - 17.0, bc.y - 17.0, 34.0, 34.0), badge, 16, Color(1, 1, 1, 0.96), font_bold)

func _draw_touch_controls(st: String, p: CSActor) -> void:
	_touch_btn(_touch_pause_pos(), TOUCH_R_PAUSE, "pause", "", Color(0.80, 0.86, 0.92))
	_touch_btn(_touch_score_pos(), TOUCH_R_SCORE, "list", "", Color(0.80, 0.86, 0.92))
	if game == null or game.player == null or p == null or not p.alive or not st in ["buy", "live"]:
		return
	var pl: CSPlayer = game.player
	# Virtual joystick: rests bottom-left, relocates under the thumb on touch-down.
	var joy_base: Vector2 = _touch_joy_base if _touch_move_id != -1 else _touch_joy_rest()
	var joy_active: bool = _touch_move_id != -1
	_c.draw_circle(joy_base + Vector2(0.0, 4.0), TOUCH_JOY_R + 4.0, Color(0, 0, 0, 0.26))
	_c.draw_circle(joy_base, TOUCH_JOY_R, Color(0.05, 0.07, 0.095, 0.42 if joy_active else 0.26))
	_c.draw_arc(joy_base, TOUCH_JOY_R, 0.0, TAU, 64, Color(1, 1, 1, 0.28 if joy_active else 0.16), 2.5, true)
	if joy_active:
		_c.draw_arc(joy_base, TOUCH_JOY_R - 14.0, 0.0, TAU, 48, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.20), 1.5, true)
	var knob: Vector2 = joy_base + _touch_joy_vec * TOUCH_JOY_TRAVEL
	_c.draw_circle(knob + Vector2(0.0, 3.0), 50.0, Color(0, 0, 0, 0.30))
	_c.draw_circle(knob, 50.0, Color(0.10, 0.13, 0.17, 0.82))
	_c.draw_arc(knob, 50.0, 0.0, TAU, 48, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.9 if joy_active else 0.40), 3.0, true)
	_c.draw_circle(knob, 13.0, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.75 if joy_active else 0.36))
	if not joy_active:
		_text_c(Rect2(joy_base.x - 90.0, joy_base.y + 26.0, 180.0, 24.0), "MOVE", 14, Color(1, 1, 1, 0.42), font_bold)

	var d: Dictionary = pl.get_weapon_def()
	var is_knife: bool = String(d["name"]) == "Knife"
	var am: Dictionary = pl.get_ammo()
	var has_scope: bool = bool(d["scope"])

	# Fire (hold for autos, tap for pistols/knife).
	_touch_btn(_touch_fire_pos(), TOUCH_R_FIRE, "crosshair", "FIRE", Color(1.0, 0.45, 0.30), true, _touch_fire_id != -1)

	# AWP scope toggle.
	_touch_btn(_touch_scope_pos(), TOUCH_R_SCOPE, "crosshair", "SCOPE", C_AMBER, has_scope, has_scope and pl.scoped)

	# Reload with a circular progress ring while reloading.
	var reloading: bool = pl.reload_timer > 0.0 and float(d["reload"]) > 0.0
	var can_reload: bool = not is_knife and int(am["reserve"]) > 0 and int(am["mag"]) < int(d["mag"])
	var rprog := -1.0
	if reloading:
		rprog = clampf(1.0 - float(pl.reload_timer) / float(d["reload"]), 0.0, 1.0)
	_touch_btn(_touch_reload_pos(), TOUCH_R_RELOAD, "restart", "RELOAD", C_AMBER, can_reload or reloading, reloading, rprog)

	_touch_btn(_touch_jump_pos(), TOUCH_R_JUMP, "arrow_up", "JUMP", Color(0.62, 0.84, 1.0))
	_touch_btn(_touch_crouch_pos(), TOUCH_R_CROUCH, "arrow_down", "CROUCH", Color(0.62, 0.84, 1.0), true, pl.touch_crouch)
	_touch_btn(_touch_swap_pos(), TOUCH_R_SWAP, "swap", "SWAP", Color(0.80, 0.86, 0.94))

	# Grenade (with remaining count).
	var has_nade: bool = pl.grenades > 0
	_touch_btn(_touch_grenade_pos(), TOUCH_R_GRENADE, "grenade", "NADE", C_T, has_nade, false, -1.0, str(pl.grenades) if has_nade else "")

	# Plant / defuse hold button, only while an objective interaction is available.
	var uact := _touch_use_action()
	if uact != "":
		var ucol: Color = C_CT if uact == "defuse" else C_T
		var uprog := -1.0
		if pl.has_method("get_action_status"):
			var ast: Dictionary = pl.get_action_status()
			if float(ast["progress"]) > 0.0:
				uprog = clampf(float(ast["progress"]), 0.0, 1.0)
		_touch_btn(_touch_use_pos(), TOUCH_R_USE, "c4", "DEFUSE" if uact == "defuse" else "PLANT", ucol, true, _touch_use_id != -1, uprog)

# ---------- Overlay entry ----------

func _draw_overlay(c: Control) -> void:
	_c = c
	_sz = c.size
	if _sz.x < 4.0 or _sz.y < 4.0:
		return
	_mouse_pos = c.get_local_mouse_position()
	_buttons.clear()
	var st := "menu"
	if game != null:
		st = String(game.get_state_name())
	if game == null or st == "menu" or game.player == null:
		if settings_visible:
			_draw_settings()
		else:
			_draw_start()
		return
	_draw_world_overlay()
	_draw_game_hud(st)
	_draw_feed()
	_draw_banner_draw()
	if death_visible and not buy_visible and not pause_visible and not end_visible:
		_draw_death_strip()
	if _touch_active() and not buy_visible and not pause_visible and not end_visible and not start_visible and not score_visible and st in ["buy", "live", "round_end"]:
		_draw_touch_controls(st, game.player)
	if buy_visible:
		_draw_buy()
	if score_visible:
		_draw_scoreboard()
	if settings_visible:
		_draw_settings()
	elif pause_visible:
		_draw_pause()
	if end_visible:
		_draw_end()
	if start_visible and not settings_visible:
		_draw_start()

func _draw_world_overlay() -> void:
	var p: CSActor = game.player
	var st := String(game.get_state_name())
	_c.draw_texture_rect(_vignette, Rect2(Vector2.ZERO, _sz), false, Color(0.01, 0.015, 0.03, 0.40))
	var low_hp := 0.0
	if p != null and p.alive and p.health <= 35:
		low_hp = (0.16 + 0.10 * sin(Time.get_ticks_msec() * 0.006)) * (1.0 - float(p.health) / 40.0)
	var red_a := clampf(hurt_flash / 0.45, 0.0, 1.0) * 0.62 + low_hp
	if red_a > 0.005 and st != "menu":
		_c.draw_texture_rect(_vignette, Rect2(Vector2.ZERO, _sz), false, Color(0.95, 0.06, 0.04, clampf(red_a, 0.0, 0.85)))

# ---------- Start / main menu ----------

func _draw_start() -> void:
	_grad(Rect2(Vector2.ZERO, _sz), Color(0.012, 0.020, 0.032, 0.88), Color(0.006, 0.010, 0.018, 0.62))
	# subtle diagonal light band on the left
	var band := PackedVector2Array([Vector2(0, 0), Vector2(760, 0), Vector2(420, _sz.y), Vector2(0, _sz.y)])
	_c.draw_polygon(band, PackedColorArray([Color(0.10, 0.14, 0.20, 0.34), Color(0.08, 0.11, 0.16, 0.10), Color(0.02, 0.03, 0.05, 0.0), Color(0.02, 0.03, 0.05, 0.0)]))
	_c.draw_rect(Rect2(156, 138, 6, 292), C_AMBER)
	_c.draw_rect(Rect2(170, 138, 2, 292), Color(1, 1, 1, 0.16))
	_text(Vector2(198, 268), "CS MINI", 146, C_TEXT, font_bold, 12, Color(0, 0, 0, 0.42))
	_text(Vector2(204, 322), "TACTICAL 5V5", 32, C_AMBER, font_bold)
	_text(Vector2(204, 360), "FIRST TO 5 ROUNDS   ·   " + (game.map.map_name.to_upper() if game != null and game.map != null else "MAP"), 19, C_DIM, font_regular)
	_c.draw_rect(Rect2(202, 392, 500, 1), Color(1, 1, 1, 0.14))
	_button("play_ct", Rect2(202, 438, 470, 80), "PLAY AS CT", "shield", C_CT)
	_button("play_t", Rect2(202, 538, 470, 80), "PLAY AS T", "crosshair", C_T)
	_button("quit", Rect2(202, 656, 230, 62), "QUIT", "power", C_RED)
	_button("settings", Rect2(450, 656, 300, 62), "SETTINGS", "gear", C_AMBER)

	# compact controls card (bottom-right)
	var pr := Rect2(_sz.x - 556, _sz.y - 536, 500, 500)
	_glass(pr, C_AMBER, 0.95)
	_icon("crosshair", Rect2(pr.position.x + 26, pr.position.y + 22, 28, 28), C_AMBER)
	_text(Vector2(pr.position.x + 66, pr.position.y + 46), "FIELD MANUAL", 22, C_TEXT, font_bold)
	_c.draw_rect(Rect2(pr.position.x + 26, pr.position.y + 66, pr.size.x - 52, 1), Color(1, 1, 1, 0.10))
	var rows := []
	if _touch_active():
		rows = [
			["JOYSTICK", "Move"],
			["SWIPE", "Aim"],
			["FIRE", "Shoot  ·  slash"],
			["SCOPE", "AWP scope"],
			["RELOAD", "Reload"],
			["SWAP", "Primary  ·  Pistol  ·  Knife"],
			["HOLD USE", "Plant / defuse bomb"],
			["JUMP", "Jump"],
			["CROUCH", "Toggle crouch"],
			["NADE", "Throw grenade"],
			["BUY", "Buy menu"],
			["PAUSE", "Scoreboard / pause"],
		]
	else:
		rows = [
			["W A S D", "Move"],
			["MOUSE", "Aim  ·  Fire"],
			["B", "Buy menu"],
			["R", "Reload"],
			["1 2 3", "Primary  ·  Pistol  ·  Knife"],
			["Q", "Last weapon"],
			["G", "Throw grenade"],
			["E", "Plant / defuse bomb"],
			["SPACE", "Jump"],
			["SHIFT  CTRL", "Walk  ·  Crouch"],
			["TAB", "Scoreboard"],
			["ESC", "Pause"],
		]
	var y: float = pr.position.y + 82.0
	for row in rows:
		var kw := _keycap(Vector2(pr.position.x + 26, y), String(row[0]), 13, C_AMBER)
		_text(Vector2(pr.position.x + 26 + kw + 16, y + 20), String(row[1]), 17, C_DIM, font_regular)
		y += 32.0

# ---------- In-game HUD ----------

func _draw_game_hud(st: String) -> void:
	var p: CSActor = game.player
	var ct_alive := 0
	var t_alive := 0
	for a in game.get_all_actors():
		if a.alive:
			if a.team == 0: ct_alive += 1
			else: t_alive += 1
	_draw_top_bar(st, ct_alive, t_alive)
	var radar_rect := Rect2(24.0, 24.0, 200.0, 200.0) if _touch_active() else Rect2(36.0, 36.0, 250.0, 250.0)
	_draw_radar(radar_rect, p)
	_draw_vitals(p)
	_draw_weapon_panel(p)
	_draw_hint(p, st)
	_draw_aim(p, st)

func _draw_top_bar(st: String, ct_alive: int, t_alive: int) -> void:
	var w := 580.0
	var h := 78.0
	var r := Rect2((_sz.x - w) * 0.5, 20.0, w, h)
	_glass(r)
	# CT side
	_c.draw_rect(Rect2(r.position.x, r.position.y, 4.0, h), C_CT)
	_icon("shield", Rect2(r.position.x + 18.0, r.position.y + 24.0, 26.0, 26.0), C_CT)
	_text(Vector2(r.position.x + 52.0, r.position.y + 42.0), "CT", 20, C_CT, font_bold)
	for i in range(ct_alive):
		_c.draw_circle(Vector2(r.position.x + 56.0 + i * 12.0, r.position.y + 57.0), 3.2, C_CT)
	_text_r(Rect2(r.position.x + 112.0, r.position.y + 8.0, 62.0, 58.0), str(game.score_ct), 40, C_TEXT, font_bold)
	# T side
	_c.draw_rect(Rect2(r.end.x - 4.0, r.position.y, 4.0, h), C_T)
	_icon("crosshair", Rect2(r.end.x - 44.0, r.position.y + 24.0, 26.0, 26.0), C_T)
	_text_r(Rect2(r.end.x - 84.0, r.position.y + 22.0, 30.0, 24.0), "T", 20, C_T, font_bold)
	for i in range(t_alive):
		_c.draw_circle(Vector2(r.end.x - 58.0 - i * 12.0, r.position.y + 57.0), 3.2, C_T)
	_text(Vector2(r.end.x - 174.0, r.position.y + 44.0), str(game.score_t), 40, C_TEXT, font_bold)
	# Center timer
	var mid := r.position.x + w * 0.5
	if game.bomb_planted:
		var secs := int(ceil(game.bomb_timer))
		var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.01)
		var bcol := Color(C_RED.r, C_RED.g, C_RED.b, pulse)
		_icon("c4", Rect2(mid - 84.0, r.position.y + 20.0, 30.0, 30.0), bcol)
		_text_c(Rect2(mid - 48.0, r.position.y + 9.0, 118.0, 44.0), "%d:%02d" % [floori(float(secs) / 60.0), secs % 60], 38, bcol, font_mono)
		_text_c(Rect2(mid - 110.0, r.position.y + 50.0, 220.0, 20.0), "BOMB PLANTED", 13, Color(C_RED.r, C_RED.g, C_RED.b, 0.9), font_bold)
	else:
		var secs2 := 0
		var tcol := C_TEXT
		if st == "buy":
			secs2 = int(ceil(game.buy_timer))
			tcol = C_AMBER
		elif st == "live":
			secs2 = int(ceil(game.round_timer))
			if secs2 <= 15: tcol = C_RED
		elif st in ["round_end", "end"]:
			secs2 = 0
			tcol = C_DIM
		else:
			secs2 = int(ceil(game.round_timer))
		_text_c(Rect2(mid - 90.0, r.position.y + 8.0, 180.0, 44.0), "%d:%02d" % [floori(float(secs2) / 60.0), secs2 % 60], 40, tcol, font_mono)
		var phase := "BUY"
		if st == "live": phase = "LIVE"
		elif st == "round_end": phase = "ROUND OVER"
		elif st == "end": phase = "MATCH OVER"
		_text_c(Rect2(mid - 120.0, r.position.y + 50.0, 240.0, 20.0), "ROUND %d  ·  %s" % [game.round_no, phase], 13, C_DIM, font_bold)

func _draw_radar(rect: Rect2, p: CSActor) -> void:
	_glass(rect)
	_c.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), Color(C_CT.r, C_CT.g, C_CT.b, 0.70))
	if game == null or game.map == null:
		return
	var csmap: CSMap = game.map
	var pad := 12.0
	var inner: float = minf(rect.size.x, rect.size.y) - pad * 2.0
	var origin: Vector2 = rect.position + rect.size * 0.5
	var scale_px: float = inner / (CSMap.GRID_W * CSMap.CELL)
	var cell_px: float = CSMap.CELL * scale_px
	var half := cell_px * 0.5
	var top_left := origin - Vector2(inner, inner) * 0.5
	_c.draw_rect(Rect2(top_left - Vector2(2.0, 2.0), Vector2(inner + 4.0, inner + 4.0)), Color(0.015, 0.022, 0.032, 0.50))
	# walls
	for j in range(CSMap.GRID_H):
		for i in range(CSMap.GRID_W):
			if csmap.LAYOUT[j][i] == "#":
				var wv := CSMap.cell_to_world(i, j)
				var px := origin + Vector2(wv.x, wv.z) * scale_px - Vector2(half, half)
				_c.draw_rect(Rect2(px + Vector2(0.6, 0.6), Vector2(cell_px - 1.2, cell_px - 1.2)), Color(0.50, 0.56, 0.64, 0.38))
	# bombsites
	for sd in [["A", csmap.site_a], ["B", csmap.site_b]]:
		var sp: Vector3 = sd[1]
		var px := origin + Vector2(sp.x, sp.z) * scale_px
		_c.draw_circle(px, cell_px * 0.62, Color(1.0, 0.56, 0.28, 0.18))
		_c.draw_arc(px, cell_px * 0.62, 0.0, TAU, 24, Color(1.0, 0.68, 0.38, 0.75), 1.6, true)
		_text_c(Rect2(px.x - 14.0, px.y - 14.0, 28.0, 28.0), String(sd[0]), 15, Color(1, 0.9, 0.78), font_bold)
	# bomb
	if game.bomb_planted or game.bomb_dropped:
		var bp: Vector3 = game.bomb_position
		var bpx := origin + Vector2(bp.x, bp.z) * scale_px
		var blink: bool = fposmod(game.bomb_timer, 0.7) < 0.38
		_c.draw_circle(bpx, 9.0 if blink else 6.5, Color(1.0, 0.30, 0.15, 0.22))
		_c.draw_circle(bpx, 4.5, Color(1.0, 0.82, 0.25) if blink else Color(1.0, 0.25, 0.12))
	# view cone + player arrow
	if p != null and p.alive:
		var ppx := origin + Vector2(p.global_position.x, p.global_position.z) * scale_px
		var fwd := p.global_transform.basis.z
		var pdir := Vector2(-fwd.x, -fwd.z).normalized()
		var cone := PackedVector2Array([ppx])
		var ang0 := pdir.angle()
		for k in range(9):
			var ang := ang0 - 0.5 + 1.0 * float(k) / 8.0
			cone.append(ppx + Vector2(cos(ang), sin(ang)) * 48.0)
		_c.draw_colored_polygon(cone, Color(0.45, 1.0, 0.55, 0.12))
	# actors
	if p != null:
		for a in game.get_all_actors():
			if not a.alive or a == p:
				continue
			var is_enemy: bool = a.team != p.team
			if is_enemy:
				var los: bool = csmap.line_of_sight(p.global_position + Vector3(0, 1.5, 0), a.global_position + Vector3(0, 1.5, 0))
				if not los and a.global_position.distance_to(p.global_position) > 11.0:
					continue
			var apx := origin + Vector2(a.global_position.x, a.global_position.z) * scale_px
			var col: Color
			if is_enemy: col = Color(1.0, 0.30, 0.24)
			elif a.team == 0: col = Color(0.38, 0.72, 1.0)
			else: col = Color(1.0, 0.66, 0.32)
			_c.draw_circle(apx, 5.5, Color(0, 0, 0, 0.55))
			_c.draw_circle(apx, 4.0, col)
			if game.bomb_carrier == a:
				_c.draw_arc(apx, 7.5, 0.0, TAU, 16, Color(1.0, 0.85, 0.3), 1.6, true)
		if p.alive:
			var ppx2 := origin + Vector2(p.global_position.x, p.global_position.z) * scale_px
			var fwd2 := p.global_transform.basis.z
			var pdir2 := Vector2(-fwd2.x, -fwd2.z).normalized()
			var side := Vector2(-pdir2.y, pdir2.x)
			var tip := ppx2 + pdir2 * 9.0
			var left := ppx2 - pdir2 * 5.0 + side * 5.0
			var right := ppx2 - pdir2 * 5.0 - side * 5.0
			_c.draw_colored_polygon(PackedVector2Array([tip + pdir2 * 1.5 + side * 1.5, left + pdir2 * 1.5 + side * 1.5, right + pdir2 * 1.5 + side * 1.5]), Color(0, 0, 0, 0.55))
			_c.draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.55, 1.0, 0.62))
			_c.draw_polyline(PackedVector2Array([tip, left, right, tip]), Color(0.05, 0.20, 0.08, 0.85), 1.4, true)

func _draw_vitals(p: CSActor) -> void:
	var r := Rect2(24.0, 236.0, 450.0, 110.0) if _touch_active() else Rect2(36.0, _sz.y - 36.0 - 110.0, 450.0, 110.0)
	_glass(r)
	var hp_col := C_GREEN
	if p.health <= 30: hp_col = C_RED
	elif p.health <= 60: hp_col = C_AMBER
	_icon("cross", Rect2(r.position.x + 18.0, r.position.y + 17.0, 34.0, 34.0), hp_col)
	_text(Vector2(r.position.x + 64.0, r.position.y + 60.0), str(p.health), 54, hp_col, font_bold)
	# thin health bar
	var bar := Rect2(r.position.x + 18.0, r.position.y + 85.0, 128.0, 4.0)
	_c.draw_rect(bar, Color(1, 1, 1, 0.12))
	_c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(p.health) / 100.0, 0.0, 1.0), bar.size.y)), hp_col)
	_c.draw_rect(Rect2(r.position.x + 160.0, r.position.y + 18.0, 1.0, r.size.y - 36.0), Color(1, 1, 1, 0.09))
	_c.draw_rect(Rect2(r.position.x + 298.0, r.position.y + 18.0, 1.0, r.size.y - 36.0), Color(1, 1, 1, 0.09))
	# armor + helmet
	var arm_col: Color = C_CT if p.armor > 0 else Color(0.48, 0.52, 0.58, 0.7)
	_icon("helmet" if p.helmet else "shield", Rect2(r.position.x + 178.0, r.position.y + 20.0, 30.0, 30.0), arm_col)
	_text(Vector2(r.position.x + 216.0, r.position.y + 56.0), str(p.armor), 42, C_TEXT if p.armor > 0 else C_DIM, font_bold)
	# money
	_text(Vector2(r.position.x + 316.0, r.position.y + 58.0), "$", 40, C_MONEY, font_bold)
	_text_r(Rect2(r.position.x + 342.0, r.position.y + 22.0, 92.0, 40.0), str(p.money), 32, C_MONEY, font_bold)

func _draw_weapon_panel(p: CSActor) -> void:
	var w := 480.0
	var h := 168.0
	var r := Rect2(_sz.x - 24.0 - w, 24.0, w, h) if _touch_active() else Rect2(_sz.x - 36.0 - w, _sz.y - 34.0 - h, w, h)
	_glass(r)
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.75))
	var d: Dictionary = p.get_weapon_def()
	var is_knife: bool = d["name"] == "Knife"
	_icon(Icons.weapon_icon_key(p.current), Rect2(r.position.x + 16.0, r.position.y + 10.0, 214.0, 84.0), Color(1, 1, 1, 0.92))
	_text(Vector2(r.position.x + 20.0, r.position.y + 103.0), String(d["name"]).to_upper(), 13, C_DIM, font_bold)
	if is_knife:
		_text_r(Rect2(r.position.x + 300.0, r.position.y + 8.0, 150.0, 64.0), "∞", 58, C_AMBER, font_bold)
	else:
		var a: Dictionary = p.get_ammo()
		var mag := int(a["mag"])
		var reserve := int(a["reserve"])
		var mag_col := C_TEXT
		if p.reload_timer > 0.0: mag_col = C_AMBER
		elif mag == 0: mag_col = C_RED
		_icon("ammo", Rect2(r.position.x + 236.0, r.position.y + 26.0, 22.0, 22.0), Color(1, 1, 1, 0.34))
		_text_r(Rect2(r.position.x + 268.0, r.position.y + 6.0, 94.0, 64.0), str(mag), 60, mag_col, font_bold)
		_text(Vector2(r.position.x + 370.0, r.position.y + 58.0), "/", 30, Color(0.6, 0.65, 0.72, 0.75), font_regular)
		_text_r(Rect2(r.position.x + 392.0, r.position.y + 24.0, 72.0, 42.0), str(reserve), 30, C_DIM, font_bold)
	_c.draw_rect(Rect2(r.position.x + 16.0, r.position.y + 108.0, r.size.x - 32.0, 1.0), Color(1, 1, 1, 0.09))
	# slot chips (icon-first, keycap tiny)
	var chip_w := 104.0
	var gap := 6.0
	for i in range(4):
		var cr := Rect2(r.position.x + 18.0 + i * (chip_w + gap), r.position.y + 117.0, chip_w, 38.0)
		var key := "1"
		var wid := p.primary
		var kind := "weapon"
		if i == 1:
			key = "2"
			wid = p.secondary
		elif i == 2:
			key = "3"
			wid = "knife"
		elif i == 3:
			key = "G"
			wid = ""
			kind = "grenade"
		var owned := true
		var active := false
		var icon_key := ""
		if kind == "grenade":
			owned = p.grenades > 0
			icon_key = "grenade"
		else:
			if wid == "":
				owned = false
			else:
				icon_key = Icons.weapon_icon_key(wid)
				active = p.current == wid
		if active:
			_grad(cr, Color(1.0, 0.80, 0.42, 0.22), Color(1.0, 0.80, 0.42, 0.06))
			_frame(cr, Color(1.0, 0.80, 0.42, 0.75), 1.2)
		else:
			_grad(cr, Color(0.10, 0.12, 0.15, 0.50 if owned else 0.26), Color(0.03, 0.04, 0.05, 0.36 if owned else 0.16))
			_frame(cr, Color(1, 1, 1, 0.10 if owned else 0.05), 1.0)
		_text(Vector2(cr.position.x + 8.0, cr.position.y + 15.0), key, 12, C_AMBER if active else Color(0.70, 0.74, 0.80, 0.8), font_bold)
		var icol: Color = Color(1, 1, 1, 0.95) if active else (Color(1, 1, 1, 0.55) if owned else Color(1, 1, 1, 0.22))
		if icon_key != "":
			if kind == "grenade":
				_icon(icon_key, Rect2(cr.position.x + 26.0, cr.position.y + 5.0, 28.0, 28.0), icol)
				_text_r(Rect2(cr.position.x + 78.0, cr.position.y + 6.0, 20.0, 26.0), str(p.grenades), 14, C_TEXT if p.grenades > 0 else Color(1, 1, 1, 0.28), font_bold)
			else:
				_icon(icon_key, Rect2(cr.position.x + 23.0, cr.position.y + 5.0, 56.0, 28.0), icol)
	if game.bomb_carrier == p:
		var br_y: float = r.end.y + 8.0 if _touch_active() else r.position.y - 38.0
		var br := Rect2(r.end.x - 112.0, br_y, 112.0, 30.0)
		_grad(br, Color(1.0, 0.36, 0.20, 0.90), Color(1.0, 0.24, 0.14, 0.80))
		_frame(br, Color(1, 1, 1, 0.22), 1.0)
		_icon("c4", Rect2(br.position.x + 9.0, br.position.y + 4.0, 22.0, 22.0), Color(1, 1, 1, 0.95))
		_text(Vector2(br.position.x + 40.0, br.position.y + 21.0), "C4", 16, Color(0.10, 0.04, 0.02), font_bold)

func _draw_hint(p: CSActor, st: String) -> void:
	_touch_hint_rect = Rect2()
	_touch_hint_kind = ""
	if not p.alive or game == null:
		return
	var action := String(game.get_interact_action(p)) if game.has_method("get_interact_action") else ""
	var key := ""
	var hint := ""
	var hcol := C_AMBER
	if action == "plant":
		key = "E"
		hint = "HOLD TO PLANT"
		hcol = C_T
	elif action == "defuse":
		key = "E"
		hint = "HOLD TO DEFUSE"
		hcol = C_CT
	elif game.can_buy(p):
		key = "B"
		hint = "BUY  %ds" % int(ceil(game.buy_time_left()))
		hcol = C_AMBER
	else:
		return
	var f: Font = font_bold
	if _touch_active():
		# On mobile the hint itself is the BUY button; plant/defuse use the HOLD USE button.
		if action == "plant":
			hint = "HOLD USE TO PLANT"
		elif action == "defuse":
			hint = "HOLD USE TO DEFUSE"
		else:
			hint = "TAP TO BUY  %ds" % int(ceil(game.buy_time_left()))
		var ttw := _tw(f, hint, 19)
		var rr := Rect2(_sz.x * 0.5 - maxf(240.0, ttw + 64.0) * 0.5, _sz.y - 106.0, maxf(240.0, ttw + 64.0), 58.0)
		_glass(rr, hcol, 0.94)
		_text_c(Rect2(rr.position.x, rr.position.y, rr.size.x, rr.size.y), hint, 19, C_TEXT, f)
		if action == "" and game.can_buy(p) and st in ["buy", "live"]:
			_touch_hint_rect = rr
			_touch_hint_kind = "buy"
		return
	var tw := _tw(f, hint, 18)
	var total := 40.0 + 12.0 + tw + 28.0
	var r := Rect2(_sz.x * 0.5 - total * 0.5, _sz.y - 88.0, total, 42.0)
	_glass(r, hcol, 0.9)
	var kw := _keycap(Vector2(r.position.x + 12.0, r.position.y + 7.0), key, 15, hcol)
	_text(Vector2(r.position.x + 12.0 + kw + 12.0, r.position.y + 27.0), hint, 18, C_TEXT, f)

# ---------- Crosshair / scope / hitmarker ----------

func _draw_aim(p: CSActor, st: String) -> void:
	if not p.alive or not st in ["buy", "live"]:
		return
	var center: Vector2 = _sz * 0.5
	var scoped: bool = p.scoped and bool(p.get_weapon_def()["scope"])
	if scoped:
		_draw_scope(center, p)
	else:
		_draw_crosshair(center, p)
	if hitmarker_timer > 0.0:
		_draw_hitmarker(center)
	# Red arcs pointing toward whoever is hitting you.
	for hit in damage_dirs:
		var local: Vector3 = p.global_transform.basis.inverse() * (Vector3(hit["from"]) - p.global_position)
		var ang := atan2(local.x, -local.z) - PI * 0.5
		var alpha := clampf(float(hit["ttl"]), 0.0, 1.0) * 0.85
		_c.draw_arc(center, 110.0, ang - 0.32, ang + 0.32, 20, Color(C_RED, alpha), 9.0, true)
	if p.has_method("get_action_status"):
		var ast: Dictionary = p.get_action_status()
		if float(ast["progress"]) > 0.0:
			_draw_progress(center, float(ast["progress"]), String(ast["label"]))
	var d: Dictionary = p.get_weapon_def()
	if d["name"] != "Knife":
		var am: Dictionary = p.get_ammo()
		if p.reload_timer > 0.0 and float(d["reload"]) > 0.0:
			var rp: float = clampf(1.0 - p.reload_timer / float(d["reload"]), 0.0, 1.0)
			var rw := 132.0
			var rbar := Rect2(center.x - rw * 0.5, center.y + 48.0, rw, 4.0)
			_c.draw_rect(Rect2(rbar.position - Vector2(2, 2), rbar.size + Vector2(4, 4)), Color(0, 0, 0, 0.55))
			_c.draw_rect(rbar, Color(1, 1, 1, 0.14))
			_c.draw_rect(Rect2(rbar.position, Vector2(rw * rp, rbar.size.y)), C_AMBER)
			_draw_center_text(center + Vector2(0, 74.0), "RELOADING", Color(1, 0.92, 0.75), 13)
		elif int(am["reserve"]) <= 0 and int(am["mag"]) <= 0:
			_draw_center_text(center + Vector2(0, 58.0), "OUT OF AMMO", C_RED, 15)

func _draw_crosshair(center: Vector2, p: CSActor) -> void:
	# The gap mirrors the real bullet spread, so it can be trusted.
	var gap: float = 4.0 + p.current_spread(p.is_crouching()) * 420.0 + p.recoil_kick * 6.0
	var arm := 8.0
	var shadow := Color(0, 0, 0, 0.72)
	var col := Color(0.42, 1.0, 0.52, 0.96)
	if p.reload_timer > 0.0:
		col = Color(1.0, 1.0, 1.0, 0.48)
	var segs := [
		[Vector2(-gap - arm, 0), Vector2(-gap, 0)],
		[Vector2(gap, 0), Vector2(gap + arm, 0)],
		[Vector2(0, -gap - arm), Vector2(0, -gap)],
		[Vector2(0, gap), Vector2(0, gap + arm)],
	]
	for s in segs:
		_c.draw_line(center + s[0], center + s[1], shadow, 5.0, true)
	for s in segs:
		_c.draw_line(center + s[0], center + s[1], col, 2.2, true)
	_c.draw_circle(center, 2.8, shadow)
	_c.draw_circle(center, 1.5, col)

func _draw_hitmarker(center: Vector2) -> void:
	var total: float = 0.34 if hitmarker_kill else 0.17
	var t: float = clampf(hitmarker_timer / total, 0.0, 1.0)
	var grow: float = 1.0 + (1.0 - t) * 0.6
	var inner: float = 6.0 * grow
	var outer: float = 15.0 * grow * (1.25 if hitmarker_kill else 1.0)
	var col: Color
	if hitmarker_kill:
		col = Color(1.0, 0.25, 0.20, t)
	elif hitmarker_head:
		col = Color(1.0, 0.85, 0.40, t)
	else:
		col = Color(1.0, 1.0, 1.0, t)
	var dirs := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for dd in dirs:
		_c.draw_line(center + dd * inner, center + dd * outer, Color(0, 0, 0, 0.6 * t), 4.5, true)
	for dd in dirs:
		_c.draw_line(center + dd * inner, center + dd * outer, col, 2.4, true)
	if hitmarker_kill:
		_c.draw_arc(center, 22.0 + (1.0 - t) * 8.0, 0.0, TAU, 32, Color(1.0, 0.25, 0.20, t * 0.55), 2.0, true)

func _draw_scope(center: Vector2, _p: CSActor) -> void:
	var r: float = minf(_sz.x, _sz.y) * 0.44
	var w := _sz.x
	var h := _sz.y
	var black := Color(0.01, 0.012, 0.015, 1.0)
	# Cover everything outside the scope's bounding square.
	_c.draw_rect(Rect2(0, 0, w, center.y - r), black)
	_c.draw_rect(Rect2(0, center.y + r, w, h - (center.y + r)), black)
	_c.draw_rect(Rect2(0, center.y - r, center.x - r, r * 2.0), black)
	_c.draw_rect(Rect2(center.x + r, center.y - r, w - (center.x + r), r * 2.0), black)
	# Soft circular cut-out inside the square (transparent inside, opaque outside).
	var sq := Rect2(center.x - r, center.y - r, r * 2.0, r * 2.0)
	if _scope_mask != null:
		_c.draw_texture_rect(_scope_mask, sq, false, Color(1, 1, 1, 1))
	else:
		_c.draw_arc(center, r * 0.92, 0.0, TAU, 96, black, r * 0.16, false)
	# Lens shading: soft inner shadow + bright rim.
	_c.draw_arc(center, r - 6.0, 0.0, TAU, 128, Color(0, 0, 0, 0.34), 14.0, true)
	_c.draw_arc(center, r * 0.94, 0.0, TAU, 128, Color(0, 0, 0, 0.20), 24.0, true)
	_c.draw_arc(center, r * 0.90, 0.0, TAU, 128, Color(0.72, 0.80, 0.86, 0.50), 3.0, true)
	_c.draw_arc(center, r * 0.86, 0.0, TAU, 128, Color(0.55, 0.68, 0.78, 0.14), 2.0, true)
	# Crosshair reticle (thin line with thick outer posts, like CS2).
	var line := Color(0.02, 0.02, 0.025, 0.94)
	var gap := 7.0
	var rr: float = r * 0.90
	_c.draw_line(center + Vector2(-rr + 8.0, 0), center + Vector2(-gap, 0), line, 2.2, true)
	_c.draw_line(center + Vector2(gap, 0), center + Vector2(rr - 8.0, 0), line, 2.2, true)
	_c.draw_line(center + Vector2(0, -rr + 8.0), center + Vector2(0, -gap), line, 2.2, true)
	_c.draw_line(center + Vector2(0, gap), center + Vector2(0, rr - 8.0), line, 2.2, true)
	_c.draw_line(center + Vector2(-rr + 8.0, 0), center + Vector2(-rr * 0.58, 0), line, 6.0, true)
	_c.draw_line(center + Vector2(rr * 0.58, 0), center + Vector2(rr - 8.0, 0), line, 6.0, true)
	_c.draw_line(center + Vector2(0, -rr + 8.0), center + Vector2(0, -rr * 0.58), line, 6.0, true)
	_c.draw_line(center + Vector2(0, rr * 0.58), center + Vector2(0, rr - 8.0), line, 6.0, true)
	# Mil-dot ticks along the thin reticle.
	for i in range(1, 5):
		var off: float = rr * 0.58 * float(i) / 4.0 + gap
		var tick: float = 8.0 if i % 2 == 0 else 5.0
		for sgn in [-1.0, 1.0]:
			_c.draw_line(center + Vector2(sgn * off, -tick), center + Vector2(sgn * off, tick), line, 1.8, true)
			_c.draw_line(center + Vector2(-tick, sgn * off), center + Vector2(tick, sgn * off), line, 1.8, true)
	_c.draw_circle(center, 2.6, Color(1.0, 0.25, 0.18, 0.95))

func _draw_progress(center: Vector2, progress: float, label: String) -> void:
	var w := 260.0
	var bar := Rect2(center.x - w * 0.5, center.y + 58.0, w, 10.0)
	_c.draw_rect(Rect2(bar.position - Vector2(2, 2), bar.size + Vector2(4, 4)), Color(0, 0, 0, 0.62))
	_c.draw_rect(bar, Color(1, 1, 1, 0.10))
	var col: Color = Color(1.0, 0.72, 0.22) if label == "plant" else Color(0.40, 0.76, 1.0)
	_c.draw_rect(Rect2(bar.position, Vector2(w * progress, bar.size.y)), col)
	var txt := ("PLANTING  %d%%" if label == "plant" else "DEFUSING  %d%%") % int(progress * 100.0)
	_draw_center_text(Vector2(center.x, center.y + 46.0), txt, Color(1, 1, 1), 15)

func _draw_center_text(pos: Vector2, text: String, color: Color, font_size: int) -> void:
	var f: Font = font_bold
	var w := _tw(f, text, font_size)
	var p0 := Vector2(pos.x - w * 0.5, pos.y)
	_c.draw_string_outline(f, p0, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.75))
	_c.draw_string(f, p0, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

# ---------- Killfeed / banner / death strip ----------

func _draw_feed() -> void:
	var y := 244.0 if _touch_active() else 36.0
	for item in killfeed_items:
		var age: float = 6.0 - float(item["ttl"])
		var a: float = clampf(float(item["ttl"]) / 0.6, 0.0, 1.0) * clampf(age / 0.12, 0.0, 1.0)
		if a <= 0.0:
			continue
		var killer := String(item["killer"])
		var victim := String(item["victim"])
		var weapon := String(item["weapon"])
		var kteam: int = int(item["kteam"])
		var vteam: int = int(item["vteam"])
		var kcol: Color = C_CT if kteam == 0 else (C_T if kteam == 1 else C_TEXT)
		var vcol: Color = C_CT if vteam == 0 else (C_T if vteam == 1 else C_TEXT)
		var w := 440.0
		var r := Rect2(_sz.x - 36.0 - w, y, w, 34.0)
		_grad(r, Color(0.06, 0.07, 0.09, 0.74 * a), Color(0.02, 0.025, 0.035, 0.58 * a))
		_frame(r, Color(1, 1, 1, 0.09 * a), 1.0)
		_c.draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Color(kcol.r, kcol.g, kcol.b, 0.85 * a))
		var name_size := 17
		var kw := _tw(font_bold, killer, name_size)
		_text(Vector2(r.position.x + 14.0, r.position.y + 24.0), killer, name_size, Color(kcol.r, kcol.g, kcol.b, a), font_bold)
		var vw := _tw(font_bold, victim, name_size)
		_text_r(Rect2(r.position.x + w - 14.0 - vw, r.position.y + 4.0, vw, 26.0), victim, name_size, Color(vcol.r, vcol.g, vcol.b, a), font_bold)
		var icon_key := Icons.weapon_icon_key(weapon)
		var ix := r.position.x + 14.0 + kw + 14.0
		var icr := Rect2(ix, r.position.y + 5.0, 52.0, 26.0)
		if weapon == "C4":
			_icon("c4", Rect2(ix + 9.0, r.position.y + 5.0, 24.0, 24.0), Color(1, 0.72, 0.36, a))
			ix += 36.0
		else:
			_icon(icon_key, icr, Color(1, 1, 1, 0.95 * a))
			ix += 60.0
		if bool(item["headshot"]):
			_icon("crosshair", Rect2(ix, r.position.y + 7.0, 21.0, 21.0), Color(1.0, 0.86, 0.42, a))
		y += 40.0

func _draw_banner_draw() -> void:
	if banner_timer <= 0.0 or banner_title == "" or start_visible:
		return
	var t := clampf(banner_timer / minf(0.35, banner_duration), 0.0, 1.0)
	var a := clampf(t, 0.0, 1.0)
	var w := 760.0
	var h := 104.0
	var r := Rect2((_sz.x - w) * 0.5, 148.0, w, h)
	_grad(r, Color(0.07, 0.085, 0.11, 0.78 * a), Color(0.02, 0.025, 0.035, 0.56 * a))
	_frame(r, Color(banner_color.r, banner_color.g, banner_color.b, 0.45 * a), 1.0)
	_c.draw_rect(Rect2(r.position.x, r.end.y - 3.0, w, 3.0), Color(banner_color.r, banner_color.g, banner_color.b, 0.92 * a))
	_text_c(Rect2(r.position.x, r.position.y + 9.0, w, 48.0), banner_title, 34, Color(1, 1, 1, a), font_bold)
	_text_c(Rect2(r.position.x, r.position.y + 56.0, w, 32.0), banner_sub, 17, Color(0.75, 0.80, 0.87, a), font_regular)

func _draw_death_strip() -> void:
	if game == null or game.player == null or game.player.alive:
		return
	var spec: CSActor = game._spectated if "_spectated" in game else null
	var w := 560.0
	var r := Rect2((_sz.x - w) * 0.5, 140.0, w, 88.0)
	_grad(r, Color(0.10, 0.035, 0.03, 0.78), Color(0.025, 0.02, 0.025, 0.62))
	_frame(r, Color(C_RED.r, C_RED.g, C_RED.b, 0.5), 1.0)
	_icon("skull", Rect2(r.position.x + 22.0, r.position.y + 15.0, 28.0, 28.0), C_RED)
	_text(Vector2(r.position.x + 60.0, r.position.y + 38.0), "YOU ARE DEAD", 26, C_RED, font_bold)
	if spec != null:
		_text(Vector2(r.position.x + 24.0, r.position.y + 72.0), "SPECTATING  " + spec.display_name.to_upper(), 17, C_TEXT, font_bold)
		var sw := _tw(font_bold, "SPECTATING  " + spec.display_name.to_upper(), 17)
		var strip_hint := "PAUSE: RESTART / MENU" if _touch_active() else "A / D OR WHEEL: SWITCH  ·  TAB: SCORE"
		_text(Vector2(r.position.x + 24.0 + sw + 18.0, r.position.y + 72.0), strip_hint, 13, C_DIM, font_regular)
	if game._death_killer != null and is_instance_valid(game._death_killer):
		var dealt: int = game._death_killer.damage_dealt_to_player
		var recap := "DAMAGE DEALT TO KILLER  %d / 100" % mini(dealt, 100)
		_text_c(Rect2(r.position.x, r.end.y + 10.0, w, 26.0), recap, 16, C_AMBER, font_bold)

# ---------- Fullscreen buy menu ----------

func _draw_buy() -> void:
	_grad(Rect2(Vector2.ZERO, _sz), Color(0.015, 0.022, 0.034, 0.66), Color(0.006, 0.010, 0.018, 0.80))
	_c.draw_rect(Rect2(0, 0, _sz.x, 132.0), Color(0.03, 0.04, 0.055, 0.55))
	_c.draw_rect(Rect2(0, 132.0, _sz.x, 1.0), Color(1, 1, 1, 0.10))
	_icon("ammo", Rect2(126.0, 46.0, 42.0, 42.0), C_AMBER)
	_text(Vector2(182.0, 82.0), "BUY MENU", 44, C_TEXT, font_bold)
	var p: CSActor = game.player
	var touch := _touch_active()
	# money + timer on the right
	var money_right: float = _sz.x - (250.0 if touch else 126.0)
	_text_r(Rect2(money_right - 384.0, 36.0, 384.0, 56.0), "$" + str(p.money), 48, C_MONEY, font_bold)
	_icon("clock", Rect2(money_right - 384.0, 52.0, 24.0, 24.0), C_AMBER)
	_text(Vector2(money_right - 354.0, 72.0), "BUY TIME  %ds" % int(ceil(game.buy_time_left())), 18, C_AMBER, font_bold)
	if touch:
		_text_c(Rect2(0, 102.0, _sz.x, 24.0), "TAP A TILE TO BUY   ·   TAP CLOSE WHEN DONE", 14, C_DIM, font_regular)
		_button("close_buy", Rect2(_sz.x - 224.0, 34.0, 196.0, 58.0), "CLOSE", "close", C_RED)
	else:
		_text_c(Rect2(0, 102.0, _sz.x, 24.0), "1–0  QUICK BUY   ·   CLICK A TILE   ·   B / ESC  CLOSE", 14, C_DIM, font_regular)
	for i in range(BUY_IDS.size()):
		var id := String(BUY_IDS[i])
		var r := _buy_tile_rect(i)
		var hover := r.has_point(_mouse_pos)
		var owned := _item_owned(id)
		var can := _item_can_buy(id)
		var price := _item_price(id)
		var enough: bool = p.money >= price
		var accent := C_AMBER
		if owned:
			accent = C_GREEN
		elif not can:
			accent = Color(0.55, 0.59, 0.64)
		if hover and can:
			_grad(r, Color(accent.r * 0.32, accent.g * 0.32, accent.b * 0.32, 0.88), Color(0.03, 0.04, 0.055, 0.86))
			_frame(r, Color(accent.r, accent.g, accent.b, 0.95), 2.0)
			_c.draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), accent)
		elif hover and owned:
			_grad(r, Color(0.12, 0.24, 0.16, 0.72), Color(0.03, 0.06, 0.04, 0.66))
			_frame(r, Color(C_GREEN.r, C_GREEN.g, C_GREEN.b, 0.75), 1.6)
		else:
			var a_top := 0.62 if not owned else 0.45
			_grad(r, Color(0.095, 0.115, 0.145, a_top), Color(0.025, 0.032, 0.045, a_top - 0.10))
			_frame(r, Color(1, 1, 1, 0.11 if enough else 0.06), 1.0)
		# keycap (keyboard shortcut hint, hidden in the touch build)
		if not touch:
			var key := String(BUY_KEYS[id])
			var kr := Rect2(r.position.x + 14.0, r.position.y + 14.0, 34.0, 30.0)
			_grad(kr, Color(0.22, 0.25, 0.30, 0.95), Color(0.09, 0.11, 0.14, 0.95))
			_frame(kr, Color(1, 1, 1, 0.22), 1.0)
			_text_c(kr, key, 16, accent if (hover or owned) else C_TEXT, font_bold)
		# icon
		var icol: Color = Color(1, 1, 1, 0.95) if (can or owned) else Color(1, 1, 1, 0.36)
		if id in ["kevlar", "helmet", "grenade"]:
			_icon(BUY_ICONS[id], Rect2(r.position.x + r.size.x * 0.5 - 48.0, r.position.y + 58.0, 96.0, 96.0), icol)
		else:
			_icon(BUY_ICONS[id], Rect2(r.position.x + r.size.x * 0.5 - 104.0, r.position.y + 58.0, 208.0, 104.0), icol)
		# labels
		_text_c(Rect2(r.position.x, r.position.y + 176.0, r.size.x, 30.0), _item_name(id).to_upper(), 19, C_TEXT if enough else Color(0.65, 0.69, 0.74), font_bold)
		if owned:
			_icon("check", Rect2(r.position.x + r.size.x * 0.5 - 62.0, r.position.y + 214.0, 24.0, 24.0), C_GREEN)
			_text(Vector2(r.position.x + r.size.x * 0.5 - 32.0, r.position.y + 233.0), "OWNED", 20, C_GREEN, font_bold)
		elif can:
			_text_c(Rect2(r.position.x, r.position.y + 212.0, r.size.x, 34.0), "$" + str(price), 26, C_MONEY if enough else C_RED, font_bold)
		else:
			_text_c(Rect2(r.position.x, r.position.y + 212.0, r.size.x, 34.0), "BUY TIME OVER", 17, Color(0.62, 0.66, 0.72), font_bold)
		if not enough and not owned and can:
			_text_c(Rect2(r.position.x, r.position.y + 212.0, r.size.x, 34.0), "$" + str(price), 26, C_RED, font_bold)

# ---------- Scoreboard / pause / match end ----------

func _draw_scoreboard() -> void:
	_c.draw_rect(Rect2(Vector2.ZERO, _sz), Color(0.008, 0.012, 0.02, 0.62))
	var pw := 820.0
	var ph := 700.0
	var r := Rect2((_sz.x - pw) * 0.5, 120.0, pw, ph)
	_grad(r, Color(0.07, 0.085, 0.11, 0.90), Color(0.025, 0.032, 0.045, 0.84))
	_frame(r, Color(1, 1, 1, 0.14), 1.0)
	_c.draw_rect(Rect2(r.position, Vector2(pw, 3.0)), C_AMBER)
	# header
	_icon("shield", Rect2(r.position.x + 26.0, r.position.y + 20.0, 28.0, 28.0), C_CT)
	_text(Vector2(r.position.x + 62.0, r.position.y + 44.0), "CT  %d" % game.score_ct, 26, C_CT, font_bold)
	_icon("crosshair", Rect2(r.end.x - 172.0, r.position.y + 20.0, 28.0, 28.0), C_T)
	_text(Vector2(r.end.x - 134.0, r.position.y + 44.0), "T  %d" % game.score_t, 26, C_T, font_bold)
	_text_c(Rect2(r.position.x, r.position.y + 16.0, pw, 34.0), "ROUND %d  ·  FIRST TO %d" % [game.round_no, int(game.WIN_ROUNDS)], 17, C_DIM, font_bold)
	_c.draw_rect(Rect2(r.position.x + 22.0, r.position.y + 62.0, pw - 44.0, 1.0), Color(1, 1, 1, 0.12))
	var rows: Array = []
	for a in game.get_all_actors():
		rows.append(a)
	rows.sort_custom(func(a, b):
		if a.team != b.team:
			return a.team < b.team
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths)
	var y := r.position.y + 76.0
	var col_x := [r.position.x + 24.0, r.position.x + 366.0, r.position.x + 430.0, r.position.x + 510.0, r.position.x + 600.0, r.position.x + 740.0]
	_text(Vector2(col_x[0], y + 16.0), "PLAYER", 13, C_DIM, font_bold)
	_text(Vector2(col_x[2], y + 16.0), "K", 13, C_DIM, font_bold)
	_text(Vector2(col_x[3], y + 16.0), "D", 13, C_DIM, font_bold)
	_text(Vector2(col_x[4], y + 16.0), "MONEY", 13, C_DIM, font_bold)
	_text(Vector2(col_x[5], y + 16.0), "WEAPON", 13, C_DIM, font_bold)
	y += 26.0
	for a in rows:
		var ar := Rect2(r.position.x + 18.0, y, pw - 36.0, 44.0)
		var team_col: Color = C_CT if a.team == 0 else C_T
		if a == game.player:
			_grad(ar, Color(team_col.r, team_col.g, team_col.b, 0.20), Color(team_col.r, team_col.g, team_col.b, 0.05))
			_frame(ar, Color(team_col.r, team_col.g, team_col.b, 0.45), 1.0)
		else:
			_grad(ar, Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.012))
		_c.draw_rect(Rect2(ar.position, Vector2(4.0, 44.0)), team_col)
		var na: Color = C_TEXT if a.alive else Color(0.56, 0.60, 0.66, 0.65)
		_icon("skull" if not a.alive else ("helmet" if a.helmet else "shield"), Rect2(ar.position.x + 14.0, ar.position.y + 10.0, 24.0, 24.0), team_col if a.alive else Color(0.55, 0.58, 0.64, 0.6))
		_text(Vector2(ar.position.x + 48.0, ar.position.y + 29.0), a.display_name, 19, na, font_bold)
		_text(Vector2(col_x[2] - ar.position.x + ar.position.x, ar.position.y + 29.0), str(a.kills), 20, C_TEXT, font_bold)
		_text(Vector2(col_x[3], ar.position.y + 29.0), str(a.deaths), 20, C_DIM, font_bold)
		_text(Vector2(col_x[4], ar.position.y + 29.0), "$" + str(a.money), 18, C_MONEY if a.alive else Color(0.55, 0.72, 0.58, 0.7), font_bold)
		if a.alive:
			_icon(Icons.weapon_icon_key(a.current), Rect2(col_x[5] - 4.0, ar.position.y + 9.0, 48.0, 24.0), Color(1, 1, 1, 0.9))
		else:
			_text(Vector2(col_x[5], ar.position.y + 28.0), "—", 18, Color(1, 1, 1, 0.3), font_bold)
		y += 48.0
	if _touch_active():
		_text_c(Rect2(r.position.x, r.end.y - 46.0, pw, 24.0), "TAP ANYWHERE TO CLOSE", 13, C_DIM, font_regular)

func _sbtn(id: String, rect: Rect2, text: String, accent: Color, active: bool = false, enabled: bool = true) -> void:
	var hover: bool = enabled and rect.has_point(_mouse_pos)
	var top := Color(0.10, 0.12, 0.15, 0.90)
	var bot := Color(0.03, 0.04, 0.052, 0.86)
	if active:
		top = Color(accent.r * 0.34, accent.g * 0.34, accent.b * 0.34, 0.95)
		bot = Color(accent.r * 0.10, accent.g * 0.10, accent.b * 0.10, 0.90)
	elif hover:
		top = Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.92)
		bot = Color(accent.r * 0.08, accent.g * 0.08, accent.b * 0.08, 0.88)
	_grad(rect, top, bot)
	var bc: Color = accent if (active or hover) else Color(accent.r, accent.g, accent.b, 0.45)
	_frame(rect, Color(accent.r, accent.g, accent.b, 0.92 if active else (0.70 if hover else 0.38)), 1.6 if (active or hover) else 1.0)
	_text_c(rect, text, 20, C_TEXT if enabled else C_DIM, font_bold)
	if enabled:
		_buttons.append({"id": id, "rect": rect, "enabled": true})

func _settings_label(rect: Rect2, title: String, sub: String) -> void:
	_text(Vector2(rect.position.x, rect.position.y + 26.0), title, 22, C_TEXT, font_bold)
	if sub != "":
		_text(Vector2(rect.position.x, rect.position.y + 49.0), sub, 14, C_DIM, font_regular)

func _settings_toggle(id: String, rect: Rect2, on: bool, accent: Color) -> void:
	var col: Color = accent if on else Color(0.55, 0.60, 0.66)
	_sbtn(id, rect, "ON" if on else "OFF", col, on)

func _draw_settings() -> void:
	_c.draw_rect(Rect2(Vector2.ZERO, _sz), Color(0.008, 0.012, 0.02, 0.72))
	var w := 1080.0
	var h := 760.0
	var x0: float = (_sz.x - w) * 0.5
	var y0: float = (_sz.y - h) * 0.5
	var r := Rect2(x0, y0, w, h)
	_grad(r, Color(0.07, 0.085, 0.112, 0.96), Color(0.022, 0.03, 0.042, 0.94))
	_frame(r, Color(1, 1, 1, 0.14), 1.0)
	_c.draw_rect(Rect2(r.position, Vector2(w, 4.0)), C_AMBER)
	_icon("gear", Rect2(x0 + 34.0, y0 + 26.0, 36.0, 36.0), C_AMBER)
	_text(Vector2(x0 + 82.0, y0 + 56.0), "GRAPHICS & PERFORMANCE", 36, C_TEXT, font_bold)
	var platform := "DESKTOP"
	if CSSettings.is_web():
		platform = "WEB BROWSER"
	elif CSSettings.is_mobile():
		platform = "MOBILE"
	_text_r(Rect2(x0 + w - 360.0, y0 + 32.0, 326.0, 30.0), "%s  ·  PROFILE %s" % [platform, CSSettings.preset_label()], 15, C_DIM, font_bold)
	_c.draw_rect(Rect2(x0 + 34.0, y0 + 76.0, w - 68.0, 1.0), Color(1, 1, 1, 0.12))

	# Quality presets.
	_text(Vector2(x0 + 38.0, y0 + 108.0), "QUALITY PRESET", 15, C_DIM, font_bold)
	var pw := 312.0
	var gap := 16.0
	var px := x0 + (w - (pw * 3.0 + gap * 2.0)) * 0.5
	_sbtn("preset_low", Rect2(px, y0 + 120.0, pw, 62.0), "LOW  ·  FAST", C_GREEN, CSSettings.preset == "low")
	_sbtn("preset_medium", Rect2(px + pw + gap, y0 + 120.0, pw, 62.0), "MEDIUM  ·  BALANCED", C_AMBER, CSSettings.preset == "medium")
	_sbtn("preset_high", Rect2(px + (pw + gap) * 2.0, y0 + 120.0, pw, 62.0), "HIGH  ·  FIDELITY", C_T, CSSettings.preset == "high")
	_c.draw_rect(Rect2(x0 + 34.0, y0 + 200.0, w - 68.0, 1.0), Color(1, 1, 1, 0.10))

	var col_w := 470.0
	var lx := x0 + 40.0
	var rx := x0 + w - 40.0 - col_w
	var ctrl_w := 180.0
	var row_y := y0 + 216.0
	var row_h := 64.0
	var step := 80.0

	# Left column: resolution scale, shadows, MSAA, FPS limit.
	var lr := Rect2(lx, row_y, col_w, row_h)
	_settings_label(lr, "3D RESOLUTION", "Internal render scale (lower = faster)")
	_sbtn("scale_down", Rect2(lx + col_w - 180.0, row_y + 6.0, 52.0, 52.0), "-", C_AMBER, false, CSSettings.render_scale > CSSettings.RENDER_SCALE_MIN + 0.001)
	_text_c(Rect2(lx + col_w - 124.0, row_y + 6.0, 68.0, 52.0), "%d%%" % int(round(CSSettings.render_scale * 100.0)), 22, C_AMBER, font_bold)
	_sbtn("scale_up", Rect2(lx + col_w - 52.0, row_y + 6.0, 52.0, 52.0), "+", C_AMBER, false, CSSettings.render_scale < CSSettings.RENDER_SCALE_MAX - 0.001)

	row_y += step
	lr = Rect2(lx, row_y, col_w, row_h)
	_settings_label(lr, "SHADOWS", "Sun shadows (main GPU cost)")
	_settings_toggle("toggle_shadows", Rect2(lx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.shadows, C_GREEN)

	row_y += step
	lr = Rect2(lx, row_y, col_w, row_h)
	_settings_label(lr, "ANTI-ALIASING", "MSAA 3D")
	_sbtn("cycle_msaa", Rect2(lx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.msaa_label(), C_T, CSSettings.msaa > 0)

	row_y += step
	lr = Rect2(lx, row_y, col_w, row_h)
	_settings_label(lr, "FPS LIMIT", "Caps GPU load and heat")
	_sbtn("cycle_fps", Rect2(lx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.fps_label(), C_AMBER, CSSettings.fps_limit > 0)

	# Right column: fog, combat effects, texture filtering.
	row_y = y0 + 216.0
	lr = Rect2(rx, row_y, col_w, row_h)
	_settings_label(lr, "ATMOSPHERIC FOG", "Distance haze")
	_settings_toggle("toggle_fog", Rect2(rx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.fog, C_GREEN)

	row_y += step
	lr = Rect2(rx, row_y, col_w, row_h)
	_settings_label(lr, "COMBAT EFFECTS", "Particles, flashes, bullet decals")
	_settings_toggle("toggle_effects", Rect2(rx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.effects, C_GREEN)

	row_y += step
	lr = Rect2(rx, row_y, col_w, row_h)
	_settings_label(lr, "TEXTURE FILTERING", "Anisotropic filtering")
	_settings_toggle("toggle_aniso", Rect2(rx + col_w - ctrl_w, row_y + 6.0, ctrl_w, 52.0), CSSettings.aniso, C_GREEN)

	row_y += step
	_text(Vector2(rx, row_y + 20.0), "TIP", 14, C_AMBER, font_bold)
	_text(Vector2(rx, row_y + 42.0), "On web/mobile use LOW or MEDIUM. Lower 3D resolution", 14, C_DIM, font_regular)
	_text(Vector2(rx, row_y + 62.0), "and OFF shadows first if the game feels slow.", 14, C_DIM, font_regular)

	# Footer buttons.
	var fy := y0 + h - 98.0
	var bw := 300.0
	var bgap := 16.0
	var bx := x0 + (w - (bw * 3.0 + bgap * 2.0)) * 0.5
	_sbtn("settings_back", Rect2(bx, fy, bw, 64.0), "BACK", C_AMBER, true)
	_sbtn("settings_defaults", Rect2(bx + bw + bgap, fy, bw, 64.0), "RECOMMENDED", C_GREEN)
	_sbtn("toggle_fullscreen", Rect2(bx + (bw + bgap) * 2.0, fy, bw, 64.0), "FULLSCREEN", C_T)

func _draw_pause() -> void:
	_c.draw_rect(Rect2(Vector2.ZERO, _sz), Color(0.008, 0.012, 0.02, 0.66))
	var w := 520.0
	var h := 488.0
	var r := Rect2((_sz.x - w) * 0.5, (_sz.y - h) * 0.5, w, h)
	_grad(r, Color(0.07, 0.085, 0.11, 0.92), Color(0.025, 0.032, 0.045, 0.88))
	_frame(r, Color(1, 1, 1, 0.14), 1.0)
	_c.draw_rect(Rect2(r.position, Vector2(w, 3.0)), C_AMBER)
	_text_c(Rect2(r.position.x, r.position.y + 24.0, w, 44.0), "PAUSED", 34, C_TEXT, font_bold)
	_text_c(Rect2(r.position.x, r.position.y + 70.0, w, 24.0), "CT %d  —  %d  T" % [game.score_ct, game.score_t], 16, C_DIM, font_bold)
	_button("resume", Rect2(r.position.x + 40.0, r.position.y + 118.0, w - 80.0, 68.0), "RESUME", "play", C_GREEN)
	_button("settings", Rect2(r.position.x + 40.0, r.position.y + 198.0, w - 80.0, 68.0), "SETTINGS", "gear", C_AMBER)
	_button("restart", Rect2(r.position.x + 40.0, r.position.y + 278.0, w - 80.0, 68.0), "RESTART", "restart", C_AMBER)
	_button("menu", Rect2(r.position.x + 40.0, r.position.y + 358.0, w - 80.0, 68.0), "MAIN MENU", "home", C_T)

func _draw_end() -> void:
	_c.draw_rect(Rect2(Vector2.ZERO, _sz), Color(0.008, 0.012, 0.02, 0.70))
	var win: bool = end_winner == (0 if game.player == null else game.player.team)
	var col: Color = C_GREEN if win else C_RED
	var w := 660.0
	var h := 470.0
	var r := Rect2((_sz.x - w) * 0.5, (_sz.y - h) * 0.5, w, h)
	_grad(r, Color(0.075, 0.09, 0.115, 0.94), Color(0.022, 0.03, 0.042, 0.90))
	_frame(r, Color(col.r, col.g, col.b, 0.55), 1.4)
	_c.draw_rect(Rect2(r.position, Vector2(w, 4.0)), col)
	_icon("star" if win else "skull", Rect2(r.position.x + w * 0.5 - 26.0, r.position.y + 28.0, 52.0, 52.0), col)
	_text_c(Rect2(r.position.x, r.position.y + 90.0, w, 54.0), "VICTORY" if win else "DEFEAT", 48, col, font_bold)
	_text_c(Rect2(r.position.x, r.position.y + 150.0, w, 34.0), "CT %d  —  %d  T" % [game.score_ct, game.score_t], 26, C_TEXT, font_bold)
	_text_c(Rect2(r.position.x, r.position.y + 190.0, w, 26.0), "MATCH COMPLETE", 15, C_DIM, font_bold)
	_button("again", Rect2(r.position.x + 34.0, r.position.y + 256.0, w - 68.0, 74.0), "PLAY AGAIN", "restart", C_AMBER)
	_button("menu", Rect2(r.position.x + 34.0, r.position.y + 350.0, w - 68.0, 74.0), "MAIN MENU", "home", C_CT)
