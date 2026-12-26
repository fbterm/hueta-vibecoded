class_name CSPlayer
extends CSActor
## First-person player controller with buy keys, plant/defuse and viewmodel animation.

@onready var camera: Camera3D = $Camera3D
var yaw: float = 0.0
var pitch: float = 0.0
var viewmodel: Node3D = null
var mouse_sens: float = 0.0022
var _want_fire: bool = false
var touch_move: Vector2 = Vector2.ZERO
var touch_crouch: bool = false
var touch_use: bool = false
var _touch_fire: bool = false
var _walk_bob: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _flash: float = 0.0
var _action_progress: float = 0.0
var _action_label: String = ""
var _shot_this_press: bool = false
var _recoil_pitch: float = 0.0
var _recoil_yaw: float = 0.0
const JUMP_VELOCITY := 6.8
const JUMP_BUFFER_TIME := 0.12
const COYOTE_TIME := 0.11
const KNIFE_SWING_TIME := 0.32
var _equip_t: float = 1.0
var _swing_t: float = 0.0
var _awp_cycle_t: float = -1.0
const AWP_CYCLE_TIME := 1.28
var _jump_held: bool = false
var _jump_buffer: float = 0.0
var _coyote: float = 0.0
var _wall_pull: float = 0.0
var _wall_tilt: float = 0.0
var _fire_buffer: float = 0.0
var _eye: float = EYE_H
var _land_dip: float = 0.0
var _bob_k: float = 0.0
var _roll: float = 0.0
const FIRE_BUFFER_TIME := 0.15
const WEAPON_SPEED := {"knife": 1.1, "usp": 1.0, "glock": 1.0, "deagle": 0.96, "mp9": 1.0, "ak47": 0.93, "m4": 0.95, "awp": 0.85}

func _ready() -> void:
	# Mark as player BEFORE super._ready() so the first-person player never builds a body model.
	is_player = true
	super._ready()
	display_name = "You"
	$Camera3D.position = Vector3(0, EYE_H, 0)
	$Camera3D.near = 0.04
	$Camera3D.far = 400.0
	$Camera3D.fov = 78.0
	refresh_viewmodel()
	_equip_t = 1.0

func on_round_reset() -> void:
	_want_fire = false
	_touch_fire = false
	touch_move = Vector2.ZERO
	touch_crouch = false
	touch_use = false
	_shot_this_press = false
	_recoil_pitch = 0.0
	_recoil_yaw = 0.0
	_sway = Vector2.ZERO
	_flash = 0.0
	_action_progress = 0.0
	_action_label = ""
	_jump_held = false
	_jump_buffer = 0.0
	_coyote = 0.0
	_wall_pull = 0.0
	_wall_tilt = 0.0
	_swing_t = 0.0
	_awp_cycle_t = -1.0
	_fire_buffer = 0.0
	_eye = EYE_H
	_land_dip = 0.0
	_bob_k = 0.0
	_roll = 0.0
	if viewmodel != null and is_instance_valid(viewmodel):
		viewmodel.visible = true

func refresh_viewmodel() -> void:
	_awp_cycle_t = -1.0
	if viewmodel != null and is_instance_valid(viewmodel):
		viewmodel.queue_free()
		viewmodel = null
	viewmodel = CSWeapons.build_viewmodel(current)
	camera.add_child(viewmodel)
	var mf := viewmodel.get_node_or_null("MuzzleFlash")
	if mf != null:
		mf.visible = false
		var ml := mf.get_node_or_null("OmniLight3D")
		if ml is OmniLight3D:
			(ml as OmniLight3D).visible = CSSettings.effects
	var prev := _equip_t
	_equip_t = 0.0
	if prev > 0.0:
		_equip_t = 0.0

func _unhandled_input(event: InputEvent) -> void:
	var game := CSGame.instance
	if not alive or game == null or not game.is_playing():
		return
	# While the fullscreen buy menu is open, the mouse belongs to the HUD.
	if game.is_buy_open():
		# Never carry a held/buffered attack through the buy overlay.
		_want_fire = false
		_fire_buffer = 0.0
		_shot_this_press = false
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var scoped_mult := 0.42 if (scoped and bool(get_weapon_def()["scope"])) else 1.0
		var sens := mouse_sens * scoped_mult
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, deg_to_rad(-85), deg_to_rad(85))
		_sway.x = clampf(_sway.x - event.relative.x * 0.00032, -0.025, 0.025)
		_sway.y = clampf(_sway.y + event.relative.y * 0.00032, -0.025, 0.025)
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_want_fire = event.pressed
			if event.pressed:
				_fire_buffer = FIRE_BUFFER_TIME
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_toggle_scope()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_cycle_weapon(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_cycle_weapon(-1)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				start_reload()
			KEY_1:
				equip("primary")
			KEY_2:
				equip("secondary")
			KEY_3:
				equip("knife")
			KEY_Q:
				equip_last()
			KEY_F:
				if alive and reload_timer <= 0.0 and not scoped:
					_inspect_t = 0.0
					_inspect_weapon = current
			KEY_G:
				_throw_grenade_action()
			KEY_4:
				_throw_utility("flash")
			KEY_5:
				_throw_utility("smoke")

var _inspect_t: float = -1.0
var _inspect_weapon: String = ""

func _apply_inspect(delta: float) -> void:
	if _inspect_t < 0.0:
		return
	# shooting, reloading, scoping or switching interrupts the animation
	if current != _inspect_weapon or reload_timer > 0.0 or fire_timer > 0.0 or scoped:
		_inspect_t = -1.0
		return
	_inspect_t += delta
	if not CSInspect.apply(viewmodel, current, _inspect_t):
		_inspect_t = -1.0

func is_crouching() -> bool:
	return Input.is_key_pressed(KEY_CTRL) or touch_crouch

func _touch_can_act() -> bool:
	var game := CSGame.instance
	return alive and game != null and game.is_playing() and not game.is_buy_open()

func _toggle_scope() -> void:
	var d := get_weapon_def()
	if bool(d["scope"]):
		scoped = not scoped
		sfx_local("beep", 0.25)

func _throw_utility(kind: String) -> void:
	var game := CSGame.instance
	if game == null or not alive or not game.is_playing() or game.is_buy_open():
		return
	if (flashes if kind == "flash" else smokes) <= 0:
		return
	if kind == "flash":
		flashes -= 1
	else:
		smokes -= 1
	game.throw_grenade(global_position + Vector3(0, EYE_H - 0.1, 0) + _aim_dir() * 0.45, _aim_dir(), self, kind)
	sfx_local("grenade")

func _throw_grenade_action() -> void:
	var game := CSGame.instance
	if game == null or not alive or not game.is_playing() or game.is_buy_open():
		return
	if grenades > 0 and game.has_method("throw_grenade"):
		grenades -= 1
		game.throw_grenade(global_position + Vector3(0, EYE_H - 0.1, 0) + _aim_dir() * 0.45, _aim_dir(), self)
		sfx_local("grenade")
		recoil_kick += 0.4

# ---------- Touch controls API (driven by the HUD on mobile builds) ----------

func set_touch_move(v: Vector2) -> void:
	touch_move = v.limit_length(1.0)

func set_touch_fire(pressed: bool) -> void:
	_touch_fire = pressed
	if pressed:
		_fire_buffer = FIRE_BUFFER_TIME

func touch_jump() -> void:
	if alive:
		_jump_buffer = JUMP_BUFFER_TIME

func touch_toggle_scope() -> void:
	if _touch_can_act():
		_toggle_scope()

func touch_reload() -> void:
	if _touch_can_act():
		start_reload()

func touch_cycle_weapon() -> void:
	if _touch_can_act():
		_cycle_weapon(1)

func touch_throw_grenade() -> void:
	_throw_grenade_action()

func toggle_touch_crouch() -> bool:
	touch_crouch = not touch_crouch
	return touch_crouch

func apply_touch_look(rel: Vector2) -> void:
	if not _touch_can_act():
		return
	var scoped_mult := 0.42 if (scoped and bool(get_weapon_def()["scope"])) else 1.0
	var sens := mouse_sens * 1.22 * scoped_mult
	yaw -= rel.x * sens
	pitch = clampf(pitch - rel.y * sens, deg_to_rad(-85), deg_to_rad(85))
	_sway.x = clampf(_sway.x - rel.x * 0.00032, -0.025, 0.025)
	_sway.y = clampf(_sway.y + rel.y * 0.00032, -0.025, 0.025)

func clear_touch_input() -> void:
	touch_move = Vector2.ZERO
	touch_use = false
	_touch_fire = false
	_want_fire = false
	_fire_buffer = 0.0
	_shot_this_press = false

func _cycle_weapon(dir: int) -> void:
	var order: Array[String] = []
	if primary != "":
		order.append(primary)
	order.append(secondary)
	order.append("knife")
	var idx := order.find(current)
	equip(order[(idx + dir + order.size()) % order.size()])

func _aim_dir() -> Vector3:
	return -camera.global_transform.basis.z.normalized()

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var game := CSGame.instance
	if game == null or not alive or player_dead_flag():
		_action_progress = 0.0
		_want_fire = false
		_touch_fire = false
		touch_move = Vector2.ZERO
		touch_use = false
		_fire_buffer = 0.0
		_shot_this_press = false
		return
	if not game.is_playing():
		_want_fire = false
		_touch_fire = false
		touch_move = Vector2.ZERO
		touch_use = false
		_fire_buffer = 0.0
		_shot_this_press = false
		_action_progress = maxf(0.0, _action_progress - delta * 3.0)
		return

	if camera == null or not is_instance_valid(camera):
		camera = get_node_or_null("Camera3D") as Camera3D
		if camera == null:
			return

	# Recoil settles back toward the player's true aim.
	# Slow recovery while spraying (the gun climbs), fast once the trigger is released.
	var firing_held := _want_fire or _touch_fire
	var spraying := firing_held and bool(get_weapon_def()["auto"]) and int(get_ammo()["mag"]) > 0
	var recover := 3.8 if spraying else 8.0
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, clampf(delta * recover, 0.0, 1.0))
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, clampf(delta * recover, 0.0, 1.0))

	rotation.y = yaw
	camera.rotation = Vector3(clampf(pitch + _recoil_pitch, deg_to_rad(-88), deg_to_rad(88)), _recoil_yaw, _roll)

	# Movement (frozen during buy time, like classic CS freeze time)
	var frozen: bool = game.get_state_name() == "buy"
	var input := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	)
	if touch_move.length_squared() > 0.0001:
		input += touch_move
	if input.length() > 1.0:
		input = input.normalized()
	var walking := Input.is_key_pressed(KEY_SHIFT)
	var crouching := is_crouching()
	var speed := WALK_SPEED if (walking or crouching) else MOVE_SPEED
	if crouching:
		speed = 2.7
	speed *= float(WEAPON_SPEED.get(current, 1.0))
	if scoped and bool(get_weapon_def()["scope"]):
		speed *= 0.6
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish := (forward * -input.y + right * input.x) * speed if not frozen else Vector3.ZERO
	var on_floor := is_on_floor()
	var accel := 14.0 if on_floor else 4.2
	if input.length_squared() < 0.001:
		accel = 16.0 if on_floor else 1.0
	velocity.x = lerpf(velocity.x, wish.x, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish.z, clampf(delta * accel, 0.0, 1.0))
	velocity.y -= GRAVITY * delta

	# Forgiving jump: input buffer + coyote time, works right after freeze time.
	var jump_down := Input.is_key_pressed(KEY_SPACE)
	if frozen:
		_jump_held = false
		_jump_buffer = 0.0
		_coyote = 0.0
	else:
		if jump_down and not _jump_held:
			_jump_buffer = JUMP_BUFFER_TIME
		_jump_held = jump_down
		_jump_buffer = maxf(0.0, _jump_buffer - delta)
		if on_floor:
			_coyote = COYOTE_TIME
		else:
			_coyote = maxf(0.0, _coyote - delta)
		if _jump_buffer > 0.0 and (on_floor or _coyote > 0.0):
			velocity.y = JUMP_VELOCITY
			_jump_buffer = 0.0
			_coyote = 0.0
			_jump_held = true
	var fall_speed := -velocity.y
	move_and_slide()
	if not on_floor and is_on_floor() and fall_speed > 4.0:
		_land_dip = minf(fall_speed * 0.016, 0.16)
		sfx_local("footstep", 0.5)

	var horiz := Vector2(velocity.x, velocity.z).length()
	var target_eye := 1.12 if crouching else EYE_H
	_eye = lerpf(_eye, target_eye, clampf(delta * 12.0, 0.0, 1.0))
	_land_dip = lerpf(_land_dip, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	var bob_target := clampf(horiz / MOVE_SPEED, 0.0, 1.0) if is_on_floor() and not scoped else 0.0
	_bob_k = lerpf(_bob_k, bob_target, clampf(delta * 8.0, 0.0, 1.0))
	_roll = lerpf(_roll, 0.0 if frozen or scoped else -input.x * 0.012, clampf(delta * 8.0, 0.0, 1.0))
	camera.position.y = _eye - _land_dip + absf(sin(_walk_bob)) * 0.028 * _bob_k
	if is_on_floor() and horiz > 0.5:
		_walk_bob += delta * (7.0 if walking else 11.0)
		if _walk_bob > PI * 2.0:
			_walk_bob -= PI * 2.0
		if fposmod(_walk_bob, PI) < delta * 12.0:
			sfx_local("footstep", 0.14 if walking or crouching else 0.26)

	var d := get_weapon_def()
	var is_scoped := scoped and bool(d["scope"])

	# FOV (scope zoom)
	var target_fov := 24.0 if is_scoped else 78.0
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 16.0, 0.0, 1.0))

	# Shooting
	if frozen:
		_want_fire = false
		_touch_fire = false
		_shot_this_press = false
		_fire_buffer = 0.0
	firing_held = _want_fire or _touch_fire
	# A click made slightly before the gun is ready still fires.
	var wants_shot := (firing_held and (bool(d["auto"]) or not _shot_this_press)) or _fire_buffer > 0.0
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	if wants_shot:
		var origin := camera.global_position
		if try_shoot(origin, _aim_dir(), horiz > 1.2, crouching):
			_shot_this_press = true
			_fire_buffer = 0.0
			if String(d["name"]) == "Knife":
				# Melee: no muzzle flash / camera kick, play a slash animation instead.
				_flash = 0.0
				_swing_t = KNIFE_SWING_TIME
			else:
				_flash = 0.05
				if current == "awp":
					_awp_cycle_t = 0.0
					scoped = false
				var rc := float(d["recoil"])
				recoil_kick += rc * 0.4
				_recoil_pitch += rc * 0.0105 + randf_range(0.0015, 0.004) * (0.5 + rc)
				_recoil_yaw += randf_range(-1.0, 1.0) * rc * 0.0055
				# A tiny camera punch on top of the recovering recoil.
				camera.position.z = 0.03
	if not firing_held:
		_shot_this_press = false
	camera.position.z = lerpf(camera.position.z, 0.0, clampf(delta * 14.0, 0.0, 1.0))

	# Auto-reload when empty
	var a := get_ammo()
	if d["name"] != "Knife" and a["mag"] <= 0 and reload_timer <= 0.0 and a["reserve"] > 0:
		start_reload()

	# Plant / defuse (hold E)
	_update_action(delta, game)

	_animate_viewmodel(delta, horiz)

func player_dead_flag() -> bool:
	return not alive

func _update_action(delta: float, game: Node) -> void:
	var holding := Input.is_key_pressed(KEY_E) or touch_use
	var action := ""
	var duration := 3.0
	if holding and game.has_method("get_interact_action"):
		action = String(game.get_interact_action(self))
		if action == "plant":
			duration = 3.0
		elif action == "defuse":
			duration = 5.0
	if action != "" and holding:
		_action_label = action
		_action_progress += delta / duration
		if _action_progress >= 1.0:
			_action_progress = 0.0
			if action == "plant":
				game.plant_bomb(self)
			else:
				game.defuse_bomb(self)
			_action_label = ""
	else:
		_action_progress = maxf(0.0, _action_progress - delta * 2.0)
		if _action_progress <= 0.0:
			_action_label = ""

func get_action_status() -> Dictionary:
	return {"label": _action_label, "progress": clampf(_action_progress, 0.0, 1.0)}

func _animate_viewmodel(delta: float, horiz: float) -> void:
	if viewmodel == null or not is_instance_valid(viewmodel):
		return
	var d := get_weapon_def()
	var is_scoped := scoped and bool(d["scope"])
	viewmodel.visible = not is_scoped and _equip_t > 0.02

	_flash = maxf(0.0, _flash - delta)
	var flash_node := viewmodel.get_node_or_null("MuzzleFlash")
	if flash_node != null:
		flash_node.visible = _flash > 0.0 and not is_scoped and current != "knife"
		if flash_node.visible:
			flash_node.rotation.z = randf_range(0.0, TAU)
			var fs := randf_range(0.85, 1.35)
			flash_node.scale = Vector3(fs, fs, fs)

	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 9.0, 0.0, 1.0))
	_equip_t = minf(1.0, _equip_t + delta * 5.0)
	var equip_k := 1.0 - smoothstep(0.0, 1.0, _equip_t)
	var bob_amt := clampf(horiz / MOVE_SPEED, 0.0, 1.0) * 0.011
	var bob_x := cos(_walk_bob) * bob_amt
	var bob_y := absf(sin(_walk_bob)) * bob_amt
	var idle := sin(Time.get_ticks_msec() * 0.0016) * 0.0035

	var reload_dip := 0.0
	var reload_roll := 0.0
	var reload_pitch := 0.0
	if reload_timer > 0.0 and float(d["reload"]) > 0.0:
		var t := clampf(1.0 - reload_timer / maxf(0.01, float(d["reload"])), 0.0, 1.0)
		# Dip the gun down, roll it toward the camera, then slap the new mag in at ~55%.
		var s := sin(t * PI)
		reload_dip = -0.17 * s
		reload_roll = 0.58 * s
		reload_pitch = 0.34 * s
		var slap := sin(clampf((t - 0.55) / 0.12, 0.0, 1.0) * PI)
		reload_dip += -0.04 * slap
		reload_pitch += 0.10 * slap

	var rest_pos: Vector3 = viewmodel.get_meta("rest_pos", Vector3(0.24, -0.22, -0.42))
	var rest_rot_deg: Vector3 = viewmodel.get_meta("rest_rot", Vector3.ZERO)
	var rest_rot := Vector3(deg_to_rad(rest_rot_deg.x), deg_to_rad(rest_rot_deg.y), deg_to_rad(rest_rot_deg.z))

	viewmodel.position = Vector3(
		rest_pos.x + _sway.x + bob_x,
		rest_pos.y + _sway.y - bob_y + idle + reload_dip - equip_k * 0.34 - recoil_kick * 0.011,
		rest_pos.z + recoil_kick * 0.032 - equip_k * 0.06
	)
	viewmodel.rotation = Vector3(
		rest_rot.x + recoil_kick * 0.075 + reload_pitch - equip_k * 0.55,
		rest_rot.y + _sway.x * 1.6,
		rest_rot.z - _sway.x * 2.2 + reload_roll + bob_x * 1.4
	)

	# AWP bolt-action cycle: pull the bolt back, eject the spent case, then
	# drive it forward to chamber the next round. This is separate from full reload.
	var awp_bolt := viewmodel.get_node_or_null("AWP_Bolt") as Node3D
	var awp_shell := viewmodel.get_node_or_null("AWP_EjectedCase") as Node3D
	if current == "awp" and _awp_cycle_t >= 0.0 and awp_bolt != null:
		_awp_cycle_t = minf(AWP_CYCLE_TIME, _awp_cycle_t + delta)
		var cycle := clampf(_awp_cycle_t / AWP_CYCLE_TIME, 0.0, 1.0)
		var pull := 0.0
		if cycle < 0.34:
			pull = smoothstep(0.0, 0.34, cycle)
		elif cycle < 0.70:
			pull = 1.0 - smoothstep(0.34, 0.70, cycle)
		awp_bolt.position = Vector3(0.047, 0.045, 0.055 + pull * 0.145)
		awp_bolt.rotation = Vector3(0.08 * pull, 0.0, -0.12 * pull)
		if awp_shell != null:
			var eject := clampf((cycle - 0.20) / 0.22, 0.0, 1.0)
			awp_shell.visible = cycle >= 0.20 and cycle < 0.48
			awp_shell.position = Vector3(0.10 + eject * 0.13, 0.07 + eject * 0.12, 0.045 + eject * 0.08)
			awp_shell.rotation = Vector3(eject * 5.2, eject * 2.4, eject * 3.8)
		if _awp_cycle_t >= AWP_CYCLE_TIME:
			_awp_cycle_t = -1.0
			awp_bolt.position = Vector3(0.047, 0.045, 0.055)
			awp_bolt.rotation = Vector3.ZERO
			if awp_shell != null:
				awp_shell.visible = false
	elif awp_bolt != null:
		awp_bolt.position = Vector3(0.047, 0.045, 0.055)
		awp_bolt.rotation = Vector3.ZERO
		if awp_shell != null:
			awp_shell.visible = false
	if current != "awp":
		_awp_cycle_t = -1.0

	# Knife: a readable three-part motion with anticipation, a fast strike,
	# and a short follow-through. Curves are evaluated from normalized time,
	# so the animation stays consistent at different frame rates.
	if current == "knife":
		_swing_t = maxf(0.0, _swing_t - delta)
		if _swing_t > 0.0:
			var p: float = clampf(1.0 - _swing_t / KNIFE_SWING_TIME, 0.0, 1.0)
			var windup: float = smoothstep(0.0, 0.10, p) * (1.0 - smoothstep(0.16, 0.29, p))
			var strike: float = smoothstep(0.17, 0.31, p) * (1.0 - smoothstep(0.43, 0.68, p))
			var follow: float = smoothstep(0.48, 1.0, p) * (1.0 - smoothstep(0.88, 1.0, p))
			var impact: float = sin(clampf((p - 0.30) / 0.16, 0.0, 1.0) * PI)
			viewmodel.position += Vector3(
				0.12 * windup - 0.43 * strike + 0.035 * follow,
				0.10 * windup + 0.055 * impact - 0.055 * strike + 0.025 * follow,
				0.055 * windup - 0.085 * strike + 0.025 * follow
			)
			viewmodel.rotation += Vector3(
				-0.13 * windup + 0.24 * strike - 0.055 * follow,
				0.34 * windup + 1.12 * strike - 0.18 * follow,
				-0.24 * windup - 1.38 * strike + 0.24 * follow
			)
	else:
		_swing_t = 0.0

	# Keep the viewmodel out of walls: pull it toward the camera and tilt the muzzle up.
	var pull_target := 0.0
	var tilt_target := 0.0
	if camera != null and is_instance_valid(camera) and is_inside_tree() and not is_scoped:
		var base_rz: float = rest_pos.z - equip_k * 0.06 + recoil_kick * 0.032
		var mz: float = float(CSWeapons.MUZZLE_Z.get(current, -0.4))
		var gun_len: float = absf(base_rz) + absf(mz) * cos(deg_to_rad(float(rest_rot_deg.x)))
		var reach: float = gun_len + 0.14
		var cam_xf: Transform3D = camera.global_transform
		var cb: Basis = cam_xf.basis
		var fwd: Vector3 = (-cb.z).normalized()
		var rt: Vector3 = cb.x.normalized()
		var upv: Vector3 = cb.y.normalized()
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var probes: Array = [
			[cam_xf.origin + rt * 0.14 - upv * 0.12, fwd],
			[cam_xf.origin + rt * 0.27 - upv * 0.16, (fwd + rt * 0.10 - upv * 0.04).normalized()],
		]
		var best_d: float = reach
		for pr in probes:
			var q := PhysicsRayQueryParameters3D.create(pr[0], pr[0] + pr[1] * reach, 1)
			q.exclude = [get_rid()]
			q.collide_with_areas = false
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				best_d = minf(best_d, pr[0].distance_to(hit["position"]))
		if best_d < reach:
			var allowed: float = maxf(0.14, best_d - 0.06)
			pull_target = clampf((reach - best_d) * 0.42, 0.0, 0.34)
			var room: float = allowed + (base_rz + pull_target)
			if absf(mz) > 0.01:
				tilt_target = acos(clampf(room / absf(mz), 0.0, 1.0))
	_wall_pull = lerpf(_wall_pull, pull_target, clampf(delta * 18.0, 0.0, 1.0))
	_wall_tilt = lerpf(_wall_tilt, tilt_target, clampf(delta * 18.0, 0.0, 1.0))
	if _wall_pull > 0.0005 or _wall_tilt > 0.0005:
		viewmodel.position.z += _wall_pull
		viewmodel.position.y += _wall_pull * 0.18
		viewmodel.rotation.x += _wall_tilt
	_apply_inspect(delta)
