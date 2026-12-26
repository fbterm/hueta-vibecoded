class_name CSGame
extends Node3D
## Main game orchestrator: rounds, economy, bomb, bots, effects, HUD.

static var instance: CSGame = null

const WIN_ROUNDS := 5
const ROUND_TIME := 105.0
const BUY_TIME := 8.0
const FREEZE_END := 20.0  # buying allowed for first 20s of a live round

var state: String = "menu"  # menu | buy | live | round_end | end
var paused: bool = false
var buy_open: bool = false
var score_open: bool = false

var score_ct: int = 0
var score_t: int = 0
var round_no: int = 1
var round_timer: float = ROUND_TIME
var buy_timer: float = BUY_TIME
var end_timer: float = 0.0
var round_elapsed: float = 0.0
var match_winner: int = -1

var player: CSPlayer = null
var actors: Array[CSActor] = []
var map: CSMap = null
var hud: CSHud = null
var menu_camera: Camera3D = null
var _player_cam: Camera3D = null
var _menu_angle: float = 1.08
var _spectated: CSActor = null
var _spectate_vm: Node3D = null
var _death_zoom_tween: Tween = null
var _death_killer: CSActor = null
var _map_rotation: int = 0
var _spectate_index: int = -1
var _bot_carry: Dictionary = {}
var _fresh_match: bool = true
var touch_ui: bool = false  # mobile builds only: virtual joystick / touch buttons

var bomb_carrier: CSActor = null
var bomb_planted: bool = false
var bomb_dropped: bool = false
var bomb_position: Vector3 = Vector3.ZERO
var bomb_site: String = ""
var bomb_timer: float = 40.0
var _beep_timer: float = 0.0
var bomb_visual: Node3D = null
var _bomb_led: MeshInstance3D = null
var _bomb_light: OmniLight3D = null

var effects_root: Node3D = null
var _effects: Array[Dictionary] = []
var _grenades: Array[Dictionary] = []
var _smokes: Array[Node3D] = []
var _flash_rect: ColorRect = null
var _util_label: Label = null
const SMOKE_RADIUS := 3.2

# Rendering nodes kept for runtime quality settings.
var world_env: WorldEnvironment = null
var sun_light: DirectionalLight3D = null
var fill_light: DirectionalLight3D = null

const CT_NAMES := ["Sgt. Ping", "Officer Clutch", "Agent 404", "Capt. Respawn"]
const T_NAMES := ["Mr. Lag", "Bomb Brian", "Spray'n'Pray", "NoScope Ned"]

func _detect_mobile_build() -> bool:
	# Touch gameplay controls are enabled only when the project is exported for mobile
	# (Android / iOS), never on the desktop/editor build.
	# CS_MINI_TEST_TOUCH=1 is a developer-only hook used by automated tests/screenshots.
	if OS.has_environment("CS_MINI_TEST_TOUCH") and OS.get_environment("CS_MINI_TEST_TOUCH") == "1":
		return true
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return true
	if OS.has_feature("web"):
		# Browser build: no compile-time mobile tag exists, so detect the device at runtime.
		# ?touch=1 / ?touch=0 force the layout on/off (handy for desktop browser testing).
		var js: Object = Engine.get_singleton("JavaScriptBridge") if Engine.has_singleton("JavaScriptBridge") else null
		if js == null:
			return false
		var forced: String = str(js.call("eval", "new URLSearchParams(window.location.search).get('touch') || ''", true))
		if forced == "1" or forced == "true":
			return true
		if forced == "0" or forced == "false":
			return false
		return bool(js.call("eval", "(navigator.maxTouchPoints || 0) > 0 || 'ontouchstart' in window || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches)", true))
	return false

func is_touch_ui() -> bool:
	return touch_ui

func set_pointer_captured(captured: bool) -> void:
	if touch_ui:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud == null or state in ["menu", "end"]:
			return
		if buy_open:
			buy_open = false
			hud.set_buy_open(false)
		elif not paused:
			toggle_pause()
		elif score_open:
			score_open = false
			hud.set_scoreboard(false)

func _ready() -> void:
	instance = self
	touch_ui = _detect_mobile_build()
	CSSettings.ensure_loaded()
	randomize()
	_setup_world()
	map = CSMap.new()
	map.name = "Map"
	map.map_variant = 0
	add_child(map)

	effects_root = Node3D.new()
	effects_root.name = "Effects"
	add_child(effects_root)
	_build_bomb_visual()

	if OS.has_feature("web"):
		_install_web_pointer_lock_shim()
	apply_graphics_settings()

	menu_camera = Camera3D.new()
	menu_camera.name = "MenuCamera"
	menu_camera.fov = 46.0
	menu_camera.near = 0.1
	menu_camera.far = 400.0
	add_child(menu_camera)
	_update_menu_camera(0.0)
	menu_camera.current = true

	hud = CSHud.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self)
	hud.show_start(true)
	set_pointer_captured(false)

func apply_graphics_settings() -> void:
	## Applies the quality profile from CSSettings (resolution scale, MSAA, shadows, fog, effects).
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = clampf(CSSettings.render_scale, 0.25, 1.0)
		vp.msaa_3d = CSSettings.msaa
	var fps_cap: int = CSSettings.fps_limit
	if fps_cap > 0 and CSSettings.is_mobile():
		# On 90/120 Hz phone displays a flat 60 cap fights vsync and produces uneven
		# frame pacing (judder). Pick the largest divisor of the panel refresh <= cap.
		var refresh: int = int(round(DisplayServer.screen_get_refresh_rate()))
		if refresh > 0 and refresh % fps_cap != 0:
			var best := 0
			for d in range(fps_cap - 1, 0, -1):
				if refresh % d == 0:
					best = d
					break
			fps_cap = best
	Engine.max_fps = fps_cap
	if sun_light != null:
		sun_light.shadow_enabled = CSSettings.shadows
		sun_light.directional_shadow_max_distance = CSSettings.shadow_distance
		if CSSettings.shadows:
			var atlas: int = 2048 if CSSettings.shadow_distance <= 60.0 else 4096
			RenderingServer.directional_shadow_atlas_set_size(atlas, true)
	if world_env != null and world_env.environment != null:
		world_env.environment.fog_enabled = CSSettings.fog
		world_env.environment.glow_enabled = CSSettings.effects
	if map != null and map.has_method("set_anisotropic_filtering"):
		map.set_anisotropic_filtering(CSSettings.aniso)
	if player != null and is_instance_valid(player) and player.viewmodel != null and is_instance_valid(player.viewmodel):
		_apply_viewmodel_fx(player.viewmodel)
	if _spectate_vm != null and is_instance_valid(_spectate_vm):
		_apply_viewmodel_fx(_spectate_vm)

func _apply_viewmodel_fx(vm: Node) -> void:
	var l := vm.get_node_or_null("MuzzleFlash/OmniLight3D")
	if l is OmniLight3D:
		(l as OmniLight3D).visible = CSSettings.effects

func _install_web_pointer_lock_shim() -> void:
	## Firefox is strict about pointer lock during browser focus transitions and on
	## re-entry after Esc. Godot requests the lock from the main loop, which can land
	## outside the original user gesture, and it never retries after a rejected or
	## browser-consumed unlock. This shim remembers the wanted state, retries on the
	## next real input event, and turns an unexpected unlock (Esc is swallowed by
	## Firefox while locked) into a synthetic Escape so the game pauses like on desktop.
	if not Engine.has_singleton("JavaScriptBridge"):
		return
	var js: Object = Engine.get_singleton("JavaScriptBridge")
	var code := """
(function(){
	if (window.__csMiniPointerLockShim) return;
	window.__csMiniPointerLockShim = true;
	const proto = HTMLCanvasElement.prototype;
	const nativeLock = proto.requestPointerLock;
	if (!nativeLock) return;
	const nativeExit = Document.prototype.exitPointerLock;
	let pending = null;
	let wanted = false;
	let wasLocked = false;

	function canvasEl() {
		return (window.GodotConfig && window.GodotConfig.canvas) || document.getElementById('canvas');
	}
	function isActive() {
		try { return !!(navigator.userActivation && navigator.userActivation.isActive); } catch (e) { return false; }
	}
	function doLock(canvas) {
		if (!canvas) return;
		try {
			const r = nativeLock.call(canvas);
			if (r && typeof r.then === 'function') {
				r.then(function(){ pending = null; }).catch(function(){ if (wanted) pending = canvas; });
			}
		} catch (e) {
			if (wanted) pending = canvas;
		}
	}
	proto.requestPointerLock = function() {
		const canvas = this;
		wanted = true;
		if (document.pointerLockElement === canvas) { pending = null; return; }
		pending = canvas;
		if (isActive()) doLock(canvas);
	};
	if (nativeExit) {
		Document.prototype.exitPointerLock = function() {
			pending = null;
			wanted = false;
			return nativeExit.apply(this, arguments);
		};
	}
	function flushPending() {
		if (!pending || !isActive()) return;
		const c = pending;
		if (!c || !c.isConnected) { pending = null; return; }
		if (document.pointerLockElement === c) { pending = null; return; }
		doLock(c);
	}
	['mousedown', 'pointerdown', 'keydown', 'touchend'].forEach(function(t) {
		window.addEventListener(t, flushPending, true);
	});
	document.addEventListener('pointerlockchange', function() {
		const c = canvasEl();
		if (document.pointerLockElement === c) {
			wasLocked = true;
			pending = null;
			return;
		}
		if (wasLocked && wanted) {
			wasLocked = false;
			try {
				if (c) {
					c.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', code: 'Escape', bubbles: true, cancelable: true}));
					c.dispatchEvent(new KeyboardEvent('keyup', {key: 'Escape', code: 'Escape', bubbles: true, cancelable: true}));
				}
			} catch (e) {}
		} else {
			wasLocked = false;
		}
		if (wanted) pending = c; else pending = null;
	});
	document.addEventListener('pointerlockerror', function() {
		if (wanted) pending = canvasEl();
	});
})();
"""
	js.call("eval", code, true)

func toggle_fullscreen() -> void:
	if OS.has_feature("web"):
		if not Engine.has_singleton("JavaScriptBridge"):
			return
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		js.call("eval", "(function(){ try { if (document.fullscreenElement) { document.exitFullscreen(); } else if (document.documentElement.requestFullscreen) { document.documentElement.requestFullscreen().catch(function(){}); } } catch (e) {} })();", true)
		return
	var w := get_window()
	if w == null:
		return
	if w.mode == Window.MODE_FULLSCREEN:
		w.mode = Window.MODE_WINDOWED
	else:
		w.mode = Window.MODE_FULLSCREEN

func _update_menu_camera(delta: float) -> void:
	_menu_angle += delta * 0.04
	var radius := 49.0
	menu_camera.position = Vector3(cos(_menu_angle) * radius, 27.0, sin(_menu_angle) * radius)
	menu_camera.look_at(Vector3(0, 1.0, -1.0), Vector3.UP)

func _setup_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.36, 0.70)
	sky_mat.sky_horizon_color = Color(0.95, 0.80, 0.62)
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 1.0
	sky_mat.ground_bottom_color = Color(0.32, 0.27, 0.20)
	sky_mat.ground_horizon_color = Color(0.74, 0.66, 0.54)
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.1
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.006
	noise.fractal_octaves = 5
	clouds.noise = noise
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.5, 0.85])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0), Color(1, 0.93, 0.85, 0.7)])
	clouds.color_ramp = ramp
	sky_mat.sky_cover = clouds
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 1.0
	e.ambient_light_energy = 0.85
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.fog_enabled = true
	e.fog_light_color = Color(0.90, 0.74, 0.58)
	e.fog_sun_scatter = 0.28
	e.fog_density = 0.0028
	e.fog_aerial_perspective = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.9
	e.tonemap_white = 5.5
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.0
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.12
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.1
	env.environment = e
	add_child(env)
	world_env = env

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-41, -38, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.87, 0.68)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 100.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	add_child(sun)
	sun_light = sun

	# Cool fill from the opposite side so shaded walls aren't black.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-28, 142, 0)
	fill.light_energy = 0.38
	fill.light_color = Color(0.62, 0.76, 1.0)
	fill.shadow_enabled = false
	add_child(fill)
	fill_light = fill

func _build_bomb_visual() -> void:
	bomb_visual = Node3D.new()
	bomb_visual.name = "C4"
	var dark := CSWeapons.mat(Color(0.13, 0.14, 0.12), 0.2, 0.7)
	var tape := CSWeapons.mat(Color(0.62, 0.55, 0.32), 0.0, 0.9)
	CSWeapons.box(bomb_visual, Vector3(0.34, 0.13, 0.24), Vector3.ZERO, dark)
	CSWeapons.box(bomb_visual, Vector3(0.35, 0.03, 0.07), Vector3.ZERO, tape)
	CSWeapons.box(bomb_visual, Vector3(0.16, 0.035, 0.12), Vector3(-0.06, 0.08, 0), CSWeapons.mat(Color(0.10, 0.32, 0.20), 0.1, 0.6))
	CSWeapons.box(bomb_visual, Vector3(0.11, 0.02, 0.09), Vector3(-0.06, 0.10, 0), CSWeapons.mat(Color(0.65, 0.7, 0.65), 0.2, 0.5))
	for i in range(3):
		CSWeapons.box(bomb_visual, Vector3(0.025, 0.025, 0.15), Vector3(0.07 + i * 0.035, 0.075, 0), CSWeapons.mat([Color(0.8, 0.15, 0.1), Color(0.9, 0.75, 0.15), Color(0.15, 0.35, 0.8)][i], 0.1, 0.6))
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(1, 0.1, 0.05)
	led_mat.emission_enabled = true
	led_mat.emission = Color(1, 0.05, 0.02)
	led_mat.emission_energy_multiplier = 5.0
	_bomb_led = CSWeapons.box(bomb_visual, Vector3(0.05, 0.045, 0.05), Vector3(0.125, 0.095, 0.07), led_mat)
	_bomb_light = OmniLight3D.new()
	_bomb_light.light_color = Color(1, 0.15, 0.05)
	_bomb_light.light_energy = 1.2
	_bomb_light.omni_range = 3.0
	_bomb_light.position = Vector3(0.125, 0.16, 0.07)
	bomb_visual.add_child(_bomb_light)
	bomb_visual.visible = false
	add_child(bomb_visual)

# ---------- Public helpers used by HUD, player and bots ----------

func is_playing() -> bool:
	return not paused and state in ["buy", "live"]

func is_buy_open() -> bool:
	return buy_open

func get_state_name() -> String:
	return state

func get_all_actors() -> Array[CSActor]:
	return actors

func get_site_center(site: int) -> Vector3:
	return map.site_a if site == 0 else map.site_b

func get_site_enemies(_team: int) -> Array[CSActor]:
	return []

func get_current_site(pos: Vector3) -> int:
	if pos.distance_to(map.site_a) <= 4.6:
		return 0
	if pos.distance_to(map.site_b) <= 4.6:
		return 1
	return -1

func can_buy(actor: CSActor) -> bool:
	if not actor.alive:
		return false
	if state == "buy":
		return true
	return state == "live" and round_elapsed < FREEZE_END

func buy_time_left() -> float:
	if state == "buy":
		return maxf(0.0, buy_timer)
	if state == "live":
		return maxf(0.0, FREEZE_END - round_elapsed)
	return 0.0

func refresh_viewmodel() -> void:
	if player != null and player.has_method("refresh_viewmodel"):
		player.refresh_viewmodel()

func sfx(sfx_name: String, vol: float = 1.0) -> void:
	var mgr := get_node_or_null("/root/SFX")
	if mgr != null:
		mgr.play(sfx_name, vol)

func sfx_at(sfx_name: String, pos: Vector3, listener: Vector3, vol: float = 1.0) -> void:
	var mgr := get_node_or_null("/root/SFX")
	if mgr != null:
		mgr.play_at(sfx_name, pos, listener, vol)

func on_player_shot(_recoil: float) -> void:
	if not CSSettings.effects or player == null or player.camera == null:
		return
	# brass casing ejected to the right of the weapon
	var t := player.camera.global_transform
	var brass := CSWeapons.mat(Color(0.85, 0.62, 0.22), 0.9, 0.3)
	var shell := CSWeapons.cyl(effects_root, 0.006, 0.028, t * Vector3(0.2, -0.14, -0.45), brass, Vector3.ZERO, 8)
	var vel := t.basis * Vector3(randf_range(1.0, 1.6), randf_range(0.8, 1.4), randf_range(-0.2, 0.3))
	_throw(shell, vel, 0.6)

## Ballistic flight with tumbling, then the node is removed.
func _throw(node: Node3D, vel: Vector3, ttl: float) -> void:
	var start := node.position
	var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	var tw := node.create_tween()
	tw.tween_method(func(t: float) -> void:
		node.position = start + vel * t + Vector3(0, -4.9 * t * t, 0)
		node.rotation = spin * t, 0.0, ttl, ttl)
	tw.tween_callback(node.queue_free)

func _burst(pos: Vector3, dir: Vector3, material: Material, count: int, size: float, speed: float) -> void:
	for i in count:
		var bit := CSWeapons.box(effects_root, Vector3(size, size, size * 2.5), pos, material)
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spread := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1))
		_throw(bit, (dir + spread * 0.7) * speed * randf_range(0.5, 1.0), randf_range(0.2, 0.4))

func on_player_hurt(_amount: float, _attacker: CSActor, _headshot: bool) -> void:
	hud.on_hurt(player.last_damage_from)

func show_hitmarker(head: bool, kill: bool = false) -> void:
	var mgr := get_node_or_null("/root/SFX")
	if mgr != null:
		mgr.play("headshot" if head else "hit", 0.6)
		if kill:
			mgr.play("hit", 0.9, 0.65)
	hud.show_hitmarker(head, kill)

func get_interact_action(actor: CSActor) -> String:
	if not actor.alive:
		return ""
	if actor.team == 1 and bomb_carrier == actor and not bomb_planted and get_current_site(actor.global_position) != -1:
		return "plant"
	if actor.team == 0 and bomb_planted and actor.global_position.distance_to(bomb_position) < 2.6:
		return "defuse"
	return ""

func plant_bomb(actor: CSActor) -> void:
	if bomb_planted or bomb_carrier != actor or actor.team != 1:
		return
	var site := get_current_site(actor.global_position)
	if site == -1:
		return
	bomb_planted = true
	bomb_dropped = false
	bomb_site = "A" if site == 0 else "B"
	bomb_position = actor.global_position + Vector3(0, 0.08, 0)
	bomb_carrier = null
	bomb_timer = 40.0
	_beep_timer = 0.1
	actor.money = mini(actor.money + 300, 16000)
	sfx("plant")
	hud.show_banner("BOMB PLANTED AT SITE " + bomb_site,
		"CT team, stop shopping and go defuse it!", 3.5, Color(1, 0.35, 0.2))
	_update_bomb_visual()

func defuse_bomb(actor: CSActor) -> void:
	if not bomb_planted or actor.team != 0 or actor.global_position.distance_to(bomb_position) > 2.8:
		return
	bomb_planted = false
	actor.money = mini(actor.money + 300, 16000)
	sfx("defuse")
	_update_bomb_visual()
	end_round(0, "BOMB DEFUSED", "CT win — crisis averted, defuse kit did its job.")

func _update_bomb_visual() -> void:
	bomb_visual.visible = bomb_planted or bomb_dropped
	if bomb_visual.visible:
		bomb_visual.position = bomb_position

# ---------- Match / round flow ----------

func start_match(player_team: int) -> void:
	score_ct = 0
	score_t = 0
	round_no = 1
	match_winner = -1
	_fresh_match = true
	_death_killer = null
	_bot_carry.clear()
	paused = false
	buy_open = false
	hud.set_buy_open(false)
	hud.set_pause(false)
	hud.show_start(false)
	hud.hide_match_end()
	hud.set_death(false)
	_clear_actors()
	if map != null and is_instance_valid(map):
		map.free()
	map = CSMap.new()
	map.name = "Map"
	map.map_variant = _map_rotation
	_map_rotation = (_map_rotation + 1) % 3
	add_child(map)
	if player == null or not is_instance_valid(player):
		player = CSPlayer.new()
		player.name = "Player"
		var cam := Camera3D.new()
		cam.name = "Camera3D"
		cam.position = Vector3(0, CSActor.EYE_H, 0)
		cam.fov = 78.0
		cam.near = 0.04
		cam.far = 400.0
		player.add_child(cam)
		add_child(player)
		_player_cam = cam
	player.team = player_team
	player.money = 800
	player.kills = 0
	player.deaths = 0
	menu_camera.current = false
	set_pointer_captured(true)
	_start_round()

func restart_match() -> void:
	var t := 0 if player == null else player.team
	if player != null:
		player.queue_free()
		player = null
	_player_cam = null
	start_match(t)

func go_to_menu() -> void:
	state = "menu"
	paused = false
	buy_open = false
	buy_open = false
	hud.set_buy_open(false)
	hud.set_pause(false)
	hud.set_death(false)
	hud.hide_match_end()
	hud.show_start(true)
	_get_player_camera()
	_clear_actors()
	bomb_planted = false
	bomb_dropped = false
	bomb_carrier = null
	_update_bomb_visual()
	menu_camera.current = true
	set_pointer_captured(false)

func toggle_pause() -> void:
	if state in ["menu", "end"]:
		return
	paused = not paused
	hud.set_pause(paused)
	if paused:
		set_pointer_captured(false)
	elif not buy_open:
		set_pointer_captured(true)

func _clear_spectate() -> void:
	if _spectate_vm != null and is_instance_valid(_spectate_vm):
		_spectate_vm.queue_free()
	_spectate_vm = null
	if _spectated != null and is_instance_valid(_spectated):
		_spectated.set_spectated(false)
	_spectated = null

func _sync_spectate_viewmodel() -> void:
	if _spectated == null or not is_instance_valid(_spectated):
		return
	var cam: Camera3D = _player_cam
	if cam == null or not is_instance_valid(cam):
		return
	var want: String = _spectated.current
	if _spectate_vm != null and is_instance_valid(_spectate_vm) and String(_spectate_vm.get_meta("weapon_id", "")) == want:
		return
	if _spectate_vm != null and is_instance_valid(_spectate_vm):
		_spectate_vm.queue_free()
	_spectate_vm = CSWeapons.build_viewmodel(want)
	_spectate_vm.set_meta("weapon_id", want)
	var mf := _spectate_vm.get_node_or_null("MuzzleFlash")
	if mf != null:
		mf.visible = false
	_apply_viewmodel_fx(_spectate_vm)
	cam.add_child(_spectate_vm)

func _clear_actors() -> void:
	_clear_spectate()
	if _player_cam != null and is_instance_valid(_player_cam) and player != null and is_instance_valid(player):
		if _player_cam.get_parent() != player:
			_player_cam.reparent(player)
	for a in actors:
		if a == player:
			continue
		if is_instance_valid(a):
			a.queue_free()
	actors.clear()
	for e in _effects:
		if is_instance_valid(e["node"]):
			e["node"].queue_free()
	_effects.clear()
	for g in _grenades:
		if is_instance_valid(g["node"]):
			g["node"].queue_free()
	_grenades.clear()
	for s in _smokes:
		if is_instance_valid(s):
			s.queue_free()
	_smokes.clear()
	if _flash_rect != null:
		_flash_rect.modulate.a = 0.0

func _get_player_camera() -> Camera3D:
	## Returns the player's camera, recovering/recreating it if it was reparented
	## to a spectated actor or freed together with that actor.
	_clear_spectate()
	if player == null:
		return null
	var cam: Camera3D = null
	if _player_cam != null and is_instance_valid(_player_cam):
		cam = _player_cam
	elif player.has_node("Camera3D"):
		cam = player.get_node("Camera3D") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "Camera3D"
		cam.fov = 78.0
		cam.near = 0.04
		cam.far = 400.0
		player.add_child(cam)
	if cam.get_parent() != player:
		cam.reparent(player)
	_player_cam = cam
	player.camera = cam
	cam.position = Vector3(0, CSActor.EYE_H, 0)
	cam.rotation = Vector3.ZERO
	cam.current = true
	cam.fov = 78.0
	cam.near = 0.04
	return cam

func _setup_round_bot(b: CSBot, pos: Vector3, bot_team: int) -> void:
	# Bots that survived the previous round keep their weapons, armor and money.
	if _bot_carry.has(b.display_name):
		var c: Dictionary = _bot_carry[b.display_name]
		b.money = int(c["money"])
		b.primary = String(c["primary"])
		b.secondary = String(c["secondary"])
		b.current = String(c["current"])
		b.ammo = (c["ammo"] as Dictionary).duplicate(true)
		b.grenades = int(c["grenades"])
		b.armor = int(c["armor"])
		b.helmet = bool(c["helmet"])
		b.reset_for_round(pos, bot_team, true)
	else:
		b.reset_for_round(pos, bot_team)
		b.buy_loadout()

func _start_round() -> void:
	# Snapshot surviving bots before the old actor nodes are freed.
	for a in actors:
		if a == player or not is_instance_valid(a) or not (a is CSBot):
			continue
		if a.alive:
			_bot_carry[a.display_name] = {
				"primary": a.primary, "secondary": a.secondary, "current": a.current,
				"ammo": a.ammo.duplicate(true), "grenades": a.grenades,
				"armor": a.armor, "helmet": a.helmet, "money": a.money,
			}
		else:
			_bot_carry.erase(a.display_name)
	var keep_player: bool = (not _fresh_match) and player != null and player.alive
	_fresh_match = false
	# Re-attach the camera before old bots (possibly holding it while spectating) are freed.
	_get_player_camera()
	_clear_actors()
	state = "buy"
	_death_killer = null
	buy_timer = BUY_TIME
	round_timer = ROUND_TIME
	round_elapsed = 0.0
	buy_open = false
	hud.set_buy_open(false)
	hud.set_death(false)
	bomb_planted = false
	bomb_dropped = false
	bomb_carrier = null
	bomb_timer = 40.0
	_update_bomb_visual()

	if player.has_method("on_round_reset"):
		player.on_round_reset()

	var pt := player.team
	var ct_count := 3 if pt == 0 else 4
	var t_count := 3 if pt == 1 else 4
	var ct_names := CT_NAMES.duplicate()
	var t_names := T_NAMES.duplicate()
	if pt == 0:
		ct_names.pop_front()
	else:
		t_names.pop_front()

	player.reset_for_round(map.ct_spawns[0] if pt == 0 else map.t_spawns[0], pt, keep_player)
	player.yaw = deg_to_rad(180) if pt == 0 else deg_to_rad(0)
	player.pitch = 0.0
	actors.append(player)

	for i in range(ct_count):
		var b := CSBot.new()
		b.display_name = ct_names[i]
		b.team = 0
		b.assigned_site = i % 2
		add_child(b)
		_setup_round_bot(b, map.ct_spawns[(i + 1) % map.ct_spawns.size()], 0)
		actors.append(b)
	for i in range(t_count):
		var b := CSBot.new()
		b.display_name = t_names[i]
		b.team = 1
		b.assigned_site = i % 2
		add_child(b)
		_setup_round_bot(b, map.t_spawns[(i + 1) % map.t_spawns.size()], 1)
		actors.append(b)

	# Bomb carrier among T actors
	var ts: Array[CSActor] = []
	for a in actors:
		if a.team == 1:
			ts.append(a)
	if not ts.is_empty():
		bomb_carrier = ts[randi_range(0, ts.size() - 1)]
		if bomb_carrier is CSBot:
			bomb_carrier.assigned_site = randi_range(0, 1)

	var freeze_msg := "Buy time! Press B for weapons — don't forget armor."
	if touch_ui:
		freeze_msg = "Buy time! Tap BUY for weapons — don't forget armor."
	if bomb_carrier == player:
		freeze_msg = "YOU ARE CARRYING THE BOMB! Plant it at site A or B (HOLD USE)."
	elif player.team == 0:
		freeze_msg = "Defend sites A & B. Stop the bomb plant!"
	hud.show_banner("ROUND %d  —  %s" % [round_no, map.map_name.to_upper()], freeze_msg, 3.5)
	sfx("round_start")

func end_round(winner: int, title: String, subtitle: String) -> void:
	if state in ["round_end", "end", "menu"]:
		return
	state = "round_end"
	var mvp: CSActor = null
	for a in actors:
		if a.team == winner and a.round_kills > 0 and (mvp == null or a.round_kills > mvp.round_kills):
			mvp = a
	if mvp != null:
		subtitle += "  |  MVP: %s (%d)" % [mvp.display_name, mvp.round_kills]
	end_timer = 5.0
	buy_open = false
	hud.set_buy_open(false)
	if winner == 0:
		score_ct += 1
	else:
		score_t += 1
	for a in actors:
		if a.team == winner:
			a.money = mini(a.money + 3250, 16000)
		else:
			a.money = mini(a.money + 1900, 16000)
	sfx("round_win" if winner == player.team else "round_lose")
	if score_ct >= WIN_ROUNDS or score_t >= WIN_ROUNDS:
		match_winner = 0 if score_ct >= WIN_ROUNDS else 1
		state = "end"
		hud.show_banner(title, subtitle, 2.5)
		hud.show_match_end(match_winner)
		set_pointer_captured(false)
	else:
		hud.show_banner(title, subtitle, 4.5, Color(0.45, 0.8, 1.0) if winner == 0 else Color(1, 0.65, 0.35))

func on_actor_died(victim: CSActor, killer: CSActor, headshot: bool) -> void:
	if killer != null and killer.team != victim.team:
		killer.round_kills += 1
		if killer == player and killer.round_kills >= 2:
			var titles := ["ДАБЛ КИЛЛ", "ТРИПЛ КИЛЛ", "ЭЙС"]
			hud.show_banner(titles[mini(killer.round_kills, 4) - 2], "%d за раунд" % killer.round_kills, 2.0)
	var w := "AWP" if killer != null and killer.current == "awp" else (String(killer.get_weapon_def()["name"]) if killer != null else "the bomb")
	hud.add_killfeed(killer.display_name if killer != null else "C4", victim.display_name, w, headshot,
		(killer.team if killer != null else -1), victim.team)
	if victim == bomb_carrier:
		bomb_carrier = null
		bomb_dropped = true
		bomb_position = victim.global_position + Vector3(0, 0.08, 0)
		_update_bomb_visual()
	if victim == _spectated and victim != player:
		# Spectated ally died: jump to the next living teammate (or the killer).
		_start_spectate(killer)
	if victim == player:
		_death_killer = killer
		sfx("headshot" if headshot else "hurt", 0.6)
		hud.set_death(true)
		if player.viewmodel != null and is_instance_valid(player.viewmodel):
			player.viewmodel.visible = false
		var flash := player.get_node_or_null("Camera3D/MuzzleFlash")
		if flash != null:
			flash.visible = false
		_start_spectate(killer)

func _living_spectate_targets() -> Array[CSActor]:
	var result: Array[CSActor] = []
	for a in actors:
		if a != null and is_instance_valid(a) and a != player and a.alive:
			result.append(a)
	return result

func _set_spectate_target(target: CSActor, zoom_killer: bool = false) -> void:
	var cam := _player_cam
	if cam == null or not is_instance_valid(cam) or target == null or not is_instance_valid(target) or not target.alive:
		return
	if _death_zoom_tween != null and _death_zoom_tween.is_running():
		_death_zoom_tween.kill()
	cam.fov = 78.0
	_clear_spectate()
	target.set_spectated(true)
	_spectated = target
	_spectate_index = _living_spectate_targets().find(target)
	cam.reparent(target)
	cam.position = Vector3(0, CSActor.EYE_H, 0)
	cam.rotation = Vector3.ZERO
	cam.fov = 78.0
	cam.current = true
	_sync_spectate_viewmodel()
	if zoom_killer:
		_death_zoom_tween = create_tween()
		_death_zoom_tween.tween_property(cam, "fov", 48.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_death_zoom_tween.tween_interval(1.05)
		_death_zoom_tween.tween_property(cam, "fov", 78.0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func cycle_spectate(direction: int) -> void:
	if player == null or player.alive:
		return
	var targets := _living_spectate_targets()
	if targets.is_empty():
		return
	var idx := targets.find(_spectated)
	if idx < 0:
		idx = 0 if direction > 0 else targets.size() - 1
	else:
		idx = posmod(idx + direction, targets.size())
	_set_spectate_target(targets[idx])

func _start_spectate(killer: CSActor) -> void:
	var targets := _living_spectate_targets()
	if targets.is_empty():
		return
	# Briefly focus the killer first; the recap then leaves the player in spectator mode.
	if killer != null and is_instance_valid(killer) and targets.has(killer):
		_death_killer = killer
		_set_spectate_target(killer, true)
		return
	var teammate: CSActor = null
	for a in targets:
		if a.team == player.team:
			teammate = a
			break
	_set_spectate_target(teammate if teammate != null else targets[0])

# ---------- Effects & grenades ----------

func _add_effect(node: Node3D, ttl: float, kind: String, extra: Dictionary = {}) -> void:
	var e := {"node": node, "ttl": ttl, "max_ttl": ttl, "kind": kind}
	e.merge(extra)
	_effects.append(e)

func _spawn_puff(pos: Vector3, color: Color, size: float, ttl: float, grow: float = 3.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_receive_shadows = true
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5 * size
	sm.height = size
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effects_root.add_child(mi)
	_add_effect(mi, ttl, "puff", {"mat": m, "alpha0": color.a, "grow": grow})

func spawn_tracer(from: Vector3, to: Vector3, color: Color, headshot: bool = false, normal: Vector3 = Vector3.UP, hit_world: bool = false, hit_actor: bool = false) -> void:
	var dist := from.distance_to(to)
	if dist < 0.2:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.4
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.035, dist)
	mi.mesh = bm
	mi.material_override = m
	mi.position = (from + to) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effects_root.add_child(mi)
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	_add_effect(mi, 0.06, "tracer")

	# muzzle kick flash at the shooter end
	var fm := StandardMaterial3D.new()
	fm.albedo_color = color
	fm.emission_enabled = true
	fm.emission = color
	fm.emission_energy_multiplier = 4.0
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flash := MeshInstance3D.new()
	var fsm := SphereMesh.new()
	fsm.radius = 0.055
	fsm.height = 0.11
	flash.mesh = fsm
	flash.material_override = fm
	flash.position = from
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effects_root.add_child(flash)
	_add_effect(flash, 0.05, "spark")

	if hit_actor and CSSettings.effects:
		_spawn_puff(to, Color(0.55, 0.02, 0.02, 0.8), 0.14, 0.22, 2.8)
		_burst(to, (to - from).normalized() * 0.6, CSWeapons.mat(Color(0.4, 0.01, 0.01), 0.0, 0.5), 8 if headshot else 4, 0.014, 2.4)

	if hit_world:
		if not CSSettings.effects:
			return
		var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
		_spawn_puff(to + n * 0.06, Color(0.82, 0.74, 0.60, 0.55), 0.22, 0.28, 3.4)
		_spawn_puff(to + n * 0.03, Color(1.0, 0.78, 0.42, 0.9), 0.075, 0.09, 1.6)
		_burst(to + n * 0.02, n, CSWeapons.glow_mat(Color(1.0, 0.7, 0.3), 4.0), 5, 0.008, 3.5)
		# bullet hole decal
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color(0.05, 0.04, 0.035, 0.9)
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var decal := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.11, 0.11)
		decal.mesh = qm
		decal.material_override = dm
		var q := Quaternion(Vector3(0, 0, 1), n)
		decal.transform = Transform3D(Basis(q), to + n * 0.012)
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effects_root.add_child(decal)
		decal.rotate_object_local(Vector3(0, 0, 1), randf() * TAU)
		_add_effect(decal, 14.0, "decal")
		# cap decals so long matches don't accumulate nodes
		var decal_count := 0
		for e in _effects:
			if e["kind"] == "decal":
				decal_count += 1
		if decal_count > 70:
			for e in _effects:
				if e["kind"] == "decal":
					if is_instance_valid(e["node"]):
						e["node"].queue_free()
					e["ttl"] = -1.0
					break
	elif hit_actor and CSSettings.effects:
		if headshot:
			_spawn_puff(to, Color(0.85, 0.12, 0.08, 0.85), 0.30, 0.30, 2.6)
			_spawn_puff(to, Color(0.55, 0.05, 0.05, 0.75), 0.16, 0.22, 2.2)
		else:
			_spawn_puff(to, Color(0.65, 0.10, 0.07, 0.65), 0.18, 0.20, 2.2)

func _explosion(pos: Vector3, max_dmg: float, radius: float, thrower: CSActor) -> void:
	sfx_at("explosion", pos, player.global_position if player != null else pos, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0.5, 0.12, 0.85)
	m.emission_enabled = true
	m.emission = Color(1, 0.35, 0.05)
	m.emission_energy_multiplier = 5.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effects_root.add_child(mi)
	_add_effect(mi, 0.42, "boom", {"mat": m})
	if CSSettings.effects:
		_spawn_puff(pos + Vector3(0, 0.6, 0), Color(0.22, 0.20, 0.18, 0.55), 1.4, 0.9, 3.6)
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.5, 0.1)
		light.light_energy = 8.0
		light.omni_range = 18.0
		light.position = pos + Vector3(0, 0.5, 0)
		effects_root.add_child(light)
		_add_effect(light, 0.35, "light")
	for a in actors:
		if not a.alive:
			continue
		var d := a.global_position.distance_to(pos)
		if d < radius:
			a.take_damage(max_dmg * (1.0 - d / radius), thrower, false, pos)

func throw_grenade(origin: Vector3, dir: Vector3, thrower: CSActor, kind: String = "he") -> void:
	var g := Node3D.new()
	g.position = origin
	var mat := CSWeapons.mat({"flash": Color(0.75, 0.77, 0.8), "smoke": Color(0.25, 0.3, 0.42)}.get(kind, Color(0.22, 0.30, 0.20)), 0.3, 0.65)
	var band := CSWeapons.mat(Color(0.55, 0.52, 0.30), 0.5, 0.5)
	CSWeapons.sphere(g, 0.085, Vector3.ZERO, mat, Vector3(1, 1.25, 1))
	CSWeapons.cyl(g, 0.055, 0.05, Vector3(0, 0.11, 0), band)
	CSWeapons.box(g, Vector3(0.02, 0.09, 0.02), Vector3(0.05, 0.12, 0), band, Vector3(0, 0, -0.4))
	effects_root.add_child(g)
	_grenades.append({
		"node": g, "vel": dir * 17.0 + Vector3(0, 4.0, 0),
		"ttl": 1.75, "owner": thrower, "type": kind
	})

## Lob a grenade so that it arrives at the target point after `time` seconds.
func lob_grenade(thrower: CSActor, target: Vector3, kind: String, time: float = 1.2) -> void:
	var origin: Vector3 = thrower.global_position + Vector3(0, CSActor.EYE_H, 0)
	var vel := (target - origin) / time
	vel.y += 10.0 * time
	throw_grenade(origin, vel.normalized(), thrower, kind)
	_grenades[-1]["vel"] = vel
	_grenades[-1]["ttl"] = time + 0.15

func _flashbang(pos: Vector3) -> void:
	sfx_at("explosion", pos, player.global_position, 0.6)
	_spawn_puff(pos, Color(1, 1, 1, 0.95), 0.6, 0.15, 4.0)
	for a in actors:
		if not a.alive:
			continue
		var eye: Vector3 = a.global_position + Vector3(0, CSActor.EYE_H, 0)
		var to := pos - eye
		if to.length() > 28.0 or not map.line_of_sight(eye, pos) or smoke_blocks(eye, pos):
			continue
		var fwd: Vector3 = -a.global_transform.basis.z
		if a == player and player.camera != null:
			fwd = -player.camera.global_transform.basis.z
		# looking away from the flash shortens the blindness a lot
		var time := 2.8 if fwd.dot(to.normalized()) > 0.3 else 0.7
		a.blind_timer = time
		if a == player:
			_flash_rect.modulate.a = 1.0
			var tw := _flash_rect.create_tween()
			tw.tween_interval(time * 0.5)
			tw.tween_property(_flash_rect, "modulate:a", 0.0, time * 0.7)

func _smoke(pos: Vector3) -> void:
	var cloud := Node3D.new()
	cloud.position = pos + Vector3(0, 1.3, 0)
	effects_root.add_child(cloud)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.72, 0.74, 0.62)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 26:
		var off := Vector3(randf_range(-1, 1), randf_range(-0.5, 0.6), randf_range(-1, 1)) * 2.2
		var ball := CSWeapons.sphere(cloud, randf_range(0.9, 1.4), off, m)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.scale = Vector3.ONE * 0.1
	_smokes.append(cloud)
	var tw := cloud.create_tween()
	tw.tween_property(cloud, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(14.0)
	tw.tween_property(cloud, "scale", Vector3.ONE * 0.01, 1.2)
	tw.tween_callback(func() -> void:
		_smokes.erase(cloud)
		cloud.queue_free())

func smoke_blocks(a: Vector3, b: Vector3) -> bool:
	for s in _smokes:
		if is_instance_valid(s):
			var near := Geometry3D.get_closest_point_to_segment(s.position, a, b)
			if near.distance_to(s.position) < SMOKE_RADIUS * s.scale.x:
				return true
	return false

func _update_utility_ui() -> void:
	if _flash_rect == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		_util_label = Label.new()
		_util_label.position = Vector2(30, 520)
		_util_label.add_theme_font_size_override("font_size", 26)
		_util_label.add_theme_constant_override("outline_size", 8)
		_util_label.add_theme_color_override("font_outline_color", Color.BLACK)
		layer.add_child(_util_label)
		_flash_rect = ColorRect.new()
		_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flash_rect.modulate.a = 0.0
		layer.add_child(_flash_rect)
	_util_label.visible = player != null and player.alive and state in ["buy", "live"]
	if player != null:
		_util_label.text = "[4] флешка: %d\n[5] дым: %d" % [player.flashes, player.smokes]

# ---------- Main loop ----------

func _process(delta: float) -> void:
	if state == "menu" and menu_camera != null and menu_camera.current:
		_update_menu_camera(delta)
	if _spectated != null:
		_sync_spectate_viewmodel()
	if hud != null:
		hud.update(delta)
	_update_utility_ui()
	# Short-lived visual effects
	for i in range(_effects.size() - 1, -1, -1):
		var e := _effects[i]
		e["ttl"] -= delta
		if e["ttl"] <= 0.0:
			if is_instance_valid(e["node"]):
				e["node"].queue_free()
			_effects.remove_at(i)
		else:
			var kind := String(e["kind"])
			if kind == "boom":
				var t := 1.0 - float(e["ttl"]) / 0.42
				var s := 1.0 + t * 5.0
				e["node"].scale = Vector3(s, s, s)
				var bm: StandardMaterial3D = e["mat"]
				bm.albedo_color.a = 0.85 * (1.0 - t)
			elif kind == "puff":
				var pt := clampf(1.0 - float(e["ttl"]) / maxf(0.001, float(e["max_ttl"])), 0.0, 1.0)
				var pm: StandardMaterial3D = e["mat"]
				var a0 := float(e.get("alpha0", 0.5))
				var g := float(e.get("grow", 3.0))
				pm.albedo_color.a = a0 * pow(1.0 - pt, 1.25)
				var sc := lerpf(0.7, g, pt)
				e["node"].scale = Vector3.ONE * sc
			elif kind == "spark":
				e["node"].scale = Vector3.ONE * clampf(float(e["ttl"]) / 0.11, 0.05, 1.0)
			elif kind == "light":
				e["node"].light_energy = 8.0 * clampf(float(e["ttl"]) / 0.35, 0.0, 1.0)
			elif kind == "muzzle":
				e["node"].scale = Vector3.ONE * clampf(float(e["ttl"]) / 0.05, 0.05, 1.0)

func _physics_process(delta: float) -> void:
	if paused or state == "menu" or state == "end":
		return
	if state == "buy":
		buy_timer -= delta
		if buy_timer <= 0.0:
			state = "live"
			hud.show_banner("GO GO GO!", "Freeze time over — stop buying, start shooting!", 2.0, Color(0.45, 1.0, 0.5))
			sfx("round_start")
		return
	if state == "round_end":
		end_timer -= delta
		if end_timer <= 0.0:
			round_no += 1
			_start_round()
		return

	# state == "live"
	round_elapsed += delta
	round_timer -= delta
	if bomb_planted:
		bomb_timer -= delta
		_beep_timer -= delta
		if _beep_timer <= 0.0:
			var listener := player.global_position if player != null else bomb_position
			sfx_at("beep", bomb_position, listener, 0.75)
			_beep_timer = clampf(bomb_timer / 12.0, 0.12, 1.0)
		if _bomb_led != null:
			_bomb_led.visible = _beep_timer > 0.04
		if _bomb_light != null:
			_bomb_light.light_energy = 1.4 if _beep_timer > 0.04 else 0.15
		if bomb_timer <= 0.0:
			bomb_planted = false
			_update_bomb_visual()
			_explosion(bomb_position, 180.0, 13.0, null)
			end_round(1, "BOOM! T WIN", "Bomb detonated. CTs forgot to check the site.")
			return

	# Bomb pickup by T actors
	if bomb_dropped:
		for a in actors:
			if a.team == 1 and a.alive and a.global_position.distance_to(bomb_position) < 1.5:
				bomb_carrier = a
				bomb_dropped = false
				_update_bomb_visual()
				break

	_update_grenades(delta)

	# Win conditions
	var ct_alive := 0
	var t_alive := 0
	for a in actors:
		if a.alive:
			if a.team == 0:
				ct_alive += 1
			else:
				t_alive += 1
	if ct_alive == 0:
		end_round(1, "T WIN — CT ELIMINATED", "No defenders left. T team takes the round.")
	elif t_alive == 0 and not bomb_planted:
		end_round(0, "CT WIN — T ELIMINATED", "Clean sweep. The bomb never got planted.")
	elif round_timer <= 0.0 and not bomb_planted:
		end_round(0, "CT WIN — TIME OUT", "T team ran out of clock. Classic.")

func _update_grenades(delta: float) -> void:
	for i in range(_grenades.size() - 1, -1, -1):
		var g := _grenades[i]
		g["ttl"] -= delta
		var vel: Vector3 = g["vel"]
		vel.y -= 20.0 * delta
		var nxt: Vector3 = g["node"].position + vel * delta
		if nxt.y < 0.12:
			nxt.y = 0.12
			vel.y = abs(vel.y) * 0.42
			vel.x *= 0.72
			vel.z *= 0.72
		var from: Vector3 = g["node"].position
		var q := PhysicsRayQueryParameters3D.create(from, nxt, 1)
		var hit: Dictionary = effects_root.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.has("normal") and absf(hit["normal"].y) < 0.7:
			vel = vel.bounce(hit["normal"]) * 0.45
			nxt = hit["position"] + hit["normal"] * 0.1
		g["node"].position = nxt
		g["node"].rotate_x(delta * 6.0)
		g["vel"] = vel
		if g["ttl"] <= 0.0:
			match String(g.get("type", "he")):
				"flash":
					_flashbang(nxt + Vector3(0, 0.4, 0))
				"smoke":
					_smoke(nxt)
				_:
					_explosion(nxt, 95.0, 7.5, g["owner"])
			g["node"].queue_free()
			_grenades.remove_at(i)

func _unhandled_input(event: InputEvent) -> void:
	if player != null and not player.alive:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				cycle_spectate(1)
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cycle_spectate(-1)
				return
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_A or event.keycode == KEY_LEFT:
				cycle_spectate(-1)
				return
			elif event.keycode == KEY_D or event.keycode == KEY_RIGHT:
				cycle_spectate(1)
				return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if state in ["buy", "live", "round_end"]:
					if buy_open:
						buy_open = false
						hud.set_buy_open(false)
					else:
						toggle_pause()
			KEY_B:
				if is_playing() and player != null and player.alive:
					if can_buy(player):
						buy_open = not buy_open
						hud.set_buy_open(buy_open)
					else:
						hud.show_banner("BUY TIME OVER", "You can only buy during the first 20 seconds.", 1.6, Color(1, 0.5, 0.3))
			KEY_TAB:
				if state != "menu":
					score_open = true
					hud.set_scoreboard(true)
	if event is InputEventKey and not event.pressed and event.keycode == KEY_TAB:
		score_open = false
		hud.set_scoreboard(false)
