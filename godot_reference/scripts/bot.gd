class_name CSBot
extends CSActor
## Lightweight T/CT bot: grid A* navigation, sight-based combat, plant/defuse.

var assigned_site: int = 0  # 0 = A, 1 = B
var goal: Vector3 = Vector3.ZERO
var path: Array[Vector3] = []
var path_idx: int = 0
var repath_timer: float = 0.0
var strafe_timer: float = 0.0
var strafe_dir: float = 1.0
var target: CSActor = null
var action_timer: float = 0.0
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _skill: float = 0.0
var _react: float = 0.0        # time left before the bot may open fire
var _track: float = 0.0        # how long the current target has been in sight
var _seen: CSActor = null
var _unseen: float = 0.0
var _alert_pos: Vector3 = Vector3.ZERO
var _alert: float = 0.0
const ALERT_TIME := 3.0

func reset_for_round(pos: Vector3, new_team: int = -1, keep_loadout: bool = false) -> void:
	super.reset_for_round(pos, new_team, keep_loadout)
	_seen = null
	_alert = 0.0
	path.clear()

func take_damage(amount: float, attacker: CSActor, headshot: bool = false, from_pos: Vector3 = Vector3.ZERO) -> void:
	super.take_damage(amount, attacker, headshot, from_pos)
	if alive and attacker != null and attacker != self and attacker.team != team:
		_alert_to(attacker.global_position)

func _alert_to(pos: Vector3) -> void:
	_alert_pos = pos
	_alert = ALERT_TIME
	repath_timer = 0.0

func _update_awareness(delta: float) -> void:
	_alert = maxf(0.0, _alert - delta)
	if target == null:
		_unseen += delta
		_track = 0.0
		return
	# A new enemy (or one lost for a while) costs a human-like reaction delay.
	if target != _seen or _unseen > 1.2:
		_react = randf_range(0.28, 0.55) / _skill
		if _alert > 0.0:
			_react *= 0.5
		_track = 0.0
	_seen = target
	_unseen = 0.0
	_track += delta
	_react = maxf(0.0, _react - delta)

func buy_loadout() -> void:
	money = mini(money + randi_range(0, 400), 16000)
	var choices: Array[String] = []
	if team == 0:
		choices = ["m4", "ak47", "mp9", "deagle", "usp"]
	else:
		choices = ["ak47", "m4", "mp9", "deagle", "glock"]
	# Prefer a rifle when affordable
	for w in choices:
		var price := int(CSWeapons.get_def(w)["price"])
		if money >= price + 300:
			buy(w)
			break
	if money >= 1650 and randf() < 0.75:
		buy("kevlar")
		if money >= 1000 and randf() < 0.6:
			buy("helmet")
	elif randf() < 0.35:
		buy("kevlar")
	if money >= 300 and randf() < 0.4:
		buy("grenade")
	equip(primary if primary != "" else secondary)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var game: CSGame = CSGame.instance
	if game == null or not game.is_playing() or not alive:
		return
	var csmap: CSMap = game.map
	if csmap == null:
		return
	if _skill <= 0.0:
		_skill = randf_range(0.8, 1.15)
	_ensure_loaded()
	if game.get_state_name() == "buy":
		set_aim_pitch(0.0)
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= 22.0 * delta
		move_and_slide()
		return

	# Pick combat target
	target = _find_target(game, csmap)
	_use_utility(game, delta)
	_update_awareness(delta)
	var moving := false
	if target != null:
		_alert_pos = target.global_position
		_alert = ALERT_TIME - 0.8  # keep chasing for a moment if the target hides
		var to := target.global_position + Vector3(0, 1.22, 0) - (global_position + Vector3(0, EYE_H, 0))
		var aim := to.normalized()
		set_aim_pitch(asin(clampf(aim.y, -1.0, 1.0)))
		# Turn toward target
		var want_yaw := atan2(-aim.x, -aim.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 11.0, 0, 1))
		strafe_timer -= delta
		if strafe_timer <= 0.0:
			strafe_timer = randf_range(0.45, 1.3)
			strafe_dir = -strafe_dir if randf() < 0.6 else strafe_dir
		var right := global_transform.basis.x * strafe_dir
		var wish := right * 2.6 + (-global_transform.basis.z) * (1.6 if to.length() > 14 else -0.8)
		if current == "knife" and to.length() > 2.2:
			# Knife out: rush the target instead of swinging at thin air.
			wish = Vector3(aim.x, 0, aim.z).normalized() * MOVE_SPEED
		elif current == "knife":
			wish = Vector3.ZERO
		velocity.x = lerpf(velocity.x, wish.x, clampf(delta * 9.0, 0, 1))
		velocity.z = lerpf(velocity.z, wish.z, clampf(delta * 9.0, 0, 1))
		action_timer = 0.0
		var on_bomb := team == 0 and game.bomb_planted and global_position.distance_to(game.bomb_position) < 2.2
		var planting := team == 1 and game.bomb_carrier == self and not game.bomb_planted and game.get_current_site(global_position) != -1
		if on_bomb or planting:
			# Commit to the objective: stand still and defuse/plant instead of strafing.
			wish = Vector3.ZERO
		# Bot inaccuracy & burst pacing
		# First bullets are sloppy, aim tightens while the target stays visible.
		var err := clampf(to.length() * 0.0013, 0.007, 0.052) / _skill
		err *= lerpf(2.4, 1.0, clampf(_track / 1.1, 0.0, 1.0))
		var shoot_dir := (aim + Vector3(randf_range(-err, err), randf_range(-err, err), randf_range(-err, err))).normalized()
		if not (on_bomb or planting) and _react <= 0.0 and try_shoot(global_position + Vector3(0, EYE_H, 0), shoot_dir, true, false):
			fire_timer += randf_range(0.08, 0.22)
			recoil_kick += 0.3
	else:
		set_aim_pitch(0.0)
		# Top up the magazine while there is nobody to shoot at.
		var wd := get_weapon_def()
		if String(wd["name"]) != "Knife" and reload_timer <= 0.0:
			var am := get_ammo()
			if int(am["mag"]) > 0 and int(am["mag"]) < int(wd["mag"]) / 2 and int(am["reserve"]) > 0:
				start_reload()
		goal = _choose_goal(game, csmap)
		# Hunt down whoever was just seen or heard, unless busy with the bomb.
		var busy: bool = game.bomb_carrier == self or (team == 0 and game.bomb_planted)
		if _alert > 0.0 and not busy:
			goal = _alert_pos
		repath_timer -= delta
		if repath_timer <= 0.0 or path.is_empty():
			repath_timer = randf_range(0.55, 0.9)
			path = csmap.find_path(global_position, goal)
			path_idx = 0
		if path_idx < path.size():
			var wp := path[path_idx]
			var flat := Vector3(wp.x - global_position.x, 0, wp.z - global_position.z)
			if flat.length() < 0.85:
				path_idx += 1
			else:
				var d := flat.normalized()
				var want_yaw := atan2(-d.x, -d.z)
				if _alert > ALERT_TIME - 0.8:
					# Just got hit: turn toward the threat first.
					want_yaw = atan2(global_position.x - _alert_pos.x, global_position.z - _alert_pos.z)
				rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 8.0, 0, 1))
				velocity.x = lerpf(velocity.x, d.x * MOVE_SPEED * 0.82, clampf(delta * 9.0, 0, 1))
				velocity.z = lerpf(velocity.z, d.z * MOVE_SPEED * 0.82, clampf(delta * 9.0, 0, 1))
				moving = true
		else:
			velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 9.0, 0, 1))
			velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 9.0, 0, 1))

	velocity.y -= 22.0 * delta
	# Simple unstuck nudge
	if _last_pos.distance_to(global_position) < 0.02 and moving:
		_stuck_timer += delta
		if _stuck_timer > 0.45:
			_stuck_timer = 0.0
			path = csmap.find_path(global_position, goal)
			path_idx = 0
			velocity.x += randf_range(-3, 3)
			velocity.z += randf_range(-3, 3)
	else:
		_stuck_timer = 0.0
	_last_pos = global_position
	move_and_slide()

	# Plant / defuse
	_update_bomb_action(delta, game)

var _util_cooldown: float = 3.0

func _use_utility(game: CSGame, delta: float) -> void:
	_util_cooldown -= delta
	if _util_cooldown > 0.0 or blind_timer > 0.0 or game.get_state_name() != "live":
		return
	_util_cooldown = 1.0
	if target != null:
		var d := global_position.distance_to(target.global_position)
		if d < 9.0 or d > 24.0 or randf() > 0.18 * _skill:
			return
		if grenades > 0:
			grenades -= 1
			game.lob_grenade(self, target.global_position + Vector3(0, 0.3, 0), "he", 1.1)
		elif flashes > 0:
			flashes -= 1
			game.lob_grenade(self, target.global_position + Vector3(0, 2.2, 0), "flash", 0.9)
		else:
			return
		_util_cooldown = 8.0
	elif team == 1 and smokes > 0 and not game.bomb_planted:
		# attackers smoke the site entrance as they approach
		var site: Vector3 = game.map.site_a if assigned_site == 0 else game.map.site_b
		var d := global_position.distance_to(site)
		if d > 10.0 and d < 22.0 and randf() < 0.25:
			smokes -= 1
			game.lob_grenade(self, global_position.lerp(site, 0.7), "smoke", 1.4)
			_util_cooldown = 10.0

func _find_target(game: Node, csmap: CSMap) -> CSActor:
	if blind_timer > 0.0:
		return null
	var best: CSActor = null
	var best_d := 42.0
	var eye := global_position + Vector3(0, EYE_H, 0)
	var forward := -global_transform.basis.z
	for a in game.actors:
		if a == self or not a.alive or a.team == team:
			continue
		var d := global_position.distance_to(a.global_position)
		if d >= best_d:
			continue
		var a_eye: Vector3 = a.global_position + Vector3(0, EYE_H, 0)
		var dir: Vector3 = (a_eye - eye).normalized()
		if forward.dot(dir) < -0.25:  # generous FOV (~210 degrees)
			continue
		if csmap.line_of_sight(eye, a_eye) and not game.smoke_blocks(eye, a_eye):
			best = a
			best_d = d
	return best

func _choose_goal(game: Node, csmap: CSMap) -> Vector3:
	var state: String = String(game.get_state_name())
	if team == 1:
		if game.bomb_planted:
			return game.bomb_position + Vector3(1.5, 0, 1.0)
		if game.bomb_carrier == self:
			return csmap.site_a if assigned_site == 0 else csmap.site_b
		if game.bomb_dropped:
			return game.bomb_position
		# Escort carrier loosely
		if game.bomb_carrier != null and is_instance_valid(game.bomb_carrier):
			return game.bomb_carrier.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		return csmap.site_a if assigned_site == 0 else csmap.site_b
	else:
		if game.bomb_planted:
			return game.bomb_position
		var carrier: CSActor = game.bomb_carrier
		var carrier_site: int = carrier.assigned_site if carrier is CSBot else 0
		if carrier != null and state == "live" and assigned_site == (1 if carrier_site == 0 else 0):
			return csmap.site_a if assigned_site == 0 else csmap.site_b
		var site := csmap.site_a if assigned_site == 0 else csmap.site_b
		return site + Vector3(randf_range(-2.0, 2.0) if assigned_site == 1 else 2.0, 0, 2.0)

func _update_bomb_action(delta: float, game: Node) -> void:
	if team == 1:
		# Planting: only the carrier, only inside a site, only while the bomb is still in hand.
		if game.bomb_carrier == self and not game.bomb_planted:
			var site: int = game.get_current_site(global_position)
			if site != -1 and global_position.distance_to(game.get_site_center(site)) < 3.8:
				action_timer += delta
				if action_timer >= 3.0:
					action_timer = 0.0
					game.plant_bomb(self)
				return
		action_timer = maxf(0.0, action_timer - delta * 2.0)
		return
	if game.bomb_planted:
		# Defusing: progress must NOT be decayed by the other branch before accumulating.
		if global_position.distance_to(game.bomb_position) < 2.2:
			action_timer += delta
			if action_timer >= 5.0:
				action_timer = 0.0
				game.defuse_bomb(self)
			return
		action_timer = maxf(0.0, action_timer - delta)
	else:
		action_timer = maxf(0.0, action_timer - delta * 2.0)

func _ensure_loaded() -> void:
	## Bots reload like players: empty magazine -> reload, dry reserve -> fall back.
	if String(get_weapon_def()["name"]) == "Knife" or reload_timer > 0.0:
		return
	var am := get_ammo()
	if int(am["mag"]) > 0:
		return
	if int(am["reserve"]) > 0:
		start_reload()
		return
	if current != secondary and secondary != "" and int(ammo.get(secondary, {}).get("mag", 0)) > 0:
		equip(secondary)
	elif current != "knife":
		equip("knife")
