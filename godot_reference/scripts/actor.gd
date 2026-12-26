class_name CSActor
extends CharacterBody3D
## Base combatant: health, armor, weapons, hitscan shooting and damage.

const EYE_H := 1.58
const HEAD_THRESHOLD := 1.50
const MOVE_SPEED := 6.2
const WALK_SPEED := 3.1
const GRAVITY := 22.0

@export var team: int = 0  # 0 = CT, 1 = T
var display_name: String = "Bot"
var is_player: bool = false
var health: int = 100
var armor: int = 0
var helmet: bool = false
var money: int = 800
var kills: int = 0
var deaths: int = 0
var alive: bool = true

var primary: String = ""
var secondary: String = "usp"
var current: String = "knife"
var last_weapon: String = ""
var spectated: bool = false
var ammo: Dictionary = {}
var grenades: int = 0
var flashes: int = 1
var smokes: int = 1
var blind_timer: float = 0.0
var round_kills: int = 0
var fire_timer: float = 0.0
var reload_timer: float = 0.0
var recoil_kick: float = 0.0
var scoped: bool = false
var bloom: float = 0.0  # extra spread built up by sustained fire (player only)
var last_damage_from: Vector3 = Vector3.ZERO
var last_attacker: CSActor = null
var damage_dealt_to_player: int = 0

var _collision: CollisionShape3D
var _visual: Node3D = null
var _upper: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _gun_holder: Node3D = null
var _name_tag: Label3D = null
var _walk_phase: float = 0.0
var _aim_pitch: float = 0.0
var _aim_pitch_target: float = 0.0
var _death_tween: Tween = null

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2
	_collision = CollisionShape3D.new()
	_collision.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.78
	_collision.shape = cap
	_collision.position = Vector3(0, 0.89, 0)
	add_child(_collision)
	_reset_inventory()
	if not is_player:
		_build_bot_visual()

func _physics_process(delta: float) -> void:
	if not alive:
		return
	fire_timer = maxf(0.0, fire_timer - delta)
	blind_timer = maxf(0.0, blind_timer - delta)
	if reload_timer > 0.0:
		reload_timer = maxf(0.0, reload_timer - delta)
		if reload_timer <= 0.0:
			_finish_reload()
	recoil_kick = lerpf(recoil_kick, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	bloom = move_toward(bloom, 0.0, delta * 0.03)
	if not is_player:
		_animate_visual(delta)

func _finish_reload() -> void:
	## Move rounds from the reserve into the magazine when the reload timer runs out.
	var d := get_weapon_def()
	var cap := int(d["mag"])
	if cap <= 0 or String(d["name"]) == "Knife":
		return
	var a := get_ammo()
	var need := cap - int(a["mag"])
	if need <= 0:
		return
	var take := mini(need, int(a["reserve"]))
	a["mag"] = int(a["mag"]) + take
	a["reserve"] = int(a["reserve"]) - take
	ammo[current] = a
	if is_player:
		sfx_local("reload", 0.5)

func _reset_inventory() -> void:
	primary = ""
	secondary = "usp" if team == 0 else "glock"
	current = "knife"
	last_weapon = ""
	ammo.clear()
	for w in CSWeapons.WEAPONS.keys():
		var d := CSWeapons.get_def(w)
		ammo[w] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	grenades = 0

func reset_for_round(pos: Vector3, new_team: int = -1, keep_loadout: bool = false) -> void:
	damage_dealt_to_player = 0
	flashes = 1
	smokes = 1
	blind_timer = 0.0
	round_kills = 0
	if new_team >= 0:
		team = new_team
	health = 100
	if not keep_loadout:
		armor = 0
		helmet = false
		grenades = 0
		_reset_inventory()
	alive = true
	fire_timer = 0.0
	reload_timer = 0.0
	recoil_kick = 0.0
	bloom = 0.0
	scoped = false
	spectated = false
	last_attacker = null
	velocity = Vector3.ZERO
	# Lift slightly off the floor plane: spawning exactly flush with the collider top
	# can fail to register a contact in Jolt, letting actors fall through the map.
	global_position = pos + Vector3(0.0, 0.06, 0.0)
	_collision.disabled = false
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	if _visual != null:
		_visual.visible = true
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO
	_aim_pitch = 0.0
	_aim_pitch_target = 0.0
	if _upper != null:
		_upper.rotation.x = 0.0
	for leg in [_leg_l, _leg_r]:
		if leg != null:
			leg.rotation.x = 0.0
			_bend_knee(leg, 0.0)
	if _gun_holder != null:
		_gun_holder.visible = true
	if _name_tag != null:
		_name_tag.visible = true
	if keep_loadout:
		# Survived last round: keep weapons, ammo, armor, helmet and grenades.
		last_weapon = ""
		if not CSWeapons.WEAPONS.has(current):
			current = secondary
		if not is_player:
			_refresh_world_gun()
	else:
		equip(secondary)
	if money < 800:
		money = 800

func get_weapon_def() -> Dictionary:
	return CSWeapons.get_def(current)

func get_ammo() -> Dictionary:
	return ammo.get(current, {"mag": 0, "reserve": 0})

func equip(id: String) -> void:
	if not alive:
		return
	var target := ""
	if id == "primary" and primary != "":
		target = primary
	elif id == "secondary":
		target = secondary
	elif id == "knife":
		target = "knife"
	elif CSWeapons.WEAPONS.has(id):
		target = id
	else:
		return
	# Re-selecting the active weapon is a no-op. In particular, it must not
	# cancel a reload or restart the first-person equip animation.
	if target == current:
		return
	last_weapon = current
	current = target
	reload_timer = 0.0
	scoped = false
	bloom = 0.0
	if is_player:
		var game := CSGame.instance
		if game != null:
			game.refresh_viewmodel()
	else:
		_refresh_world_gun()

func equip_last() -> bool:
	## Quick-switch back to the previously equipped weapon (Q).
	if not alive or last_weapon == "" or last_weapon == current:
		return false
	if not CSWeapons.WEAPONS.has(last_weapon):
		return false
	equip(last_weapon)
	return true

func set_spectated(v: bool) -> void:
	spectated = v
	if _visual != null:
		_visual.visible = not v
	if _name_tag != null:
		_name_tag.visible = not v

func buy(id: String) -> bool:
	if not alive:
		return false
	var game := CSGame.instance
	if game == null or not game.can_buy(self):
		return false
	if id == "kevlar":
		if armor >= 100 or money < 650:
			return false
		money -= 650
		armor = 100
		return true
	if id == "helmet":
		if helmet or money < 1000:
			return false
		money -= 1000
		helmet = true
		if armor < 100:
			armor = 100
		return true
	if id == "grenade":
		if grenades >= 2 or money < 300:
			return false
		money -= 300
		grenades += 1
		return true
	if not CSWeapons.WEAPONS.has(id):
		return false
	var d := CSWeapons.get_def(id)
	if money < int(d["price"]):
		return false
	money -= int(d["price"])
	ammo[id] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	if int(d["slot"]) == 1:
		primary = id
		if current != id:
			last_weapon = current
			current = id
	elif int(d["slot"]) == 2:
		secondary = id
		if current != id:
			last_weapon = current
			current = id
	reload_timer = 0.0
	if is_player:
		if game.has_method("refresh_viewmodel"):
			game.refresh_viewmodel()
		if game.has_method("sfx"):
			game.sfx("buy")
	else:
		_refresh_world_gun()
	return true

func start_reload() -> void:
	if not alive or reload_timer > 0.0:
		return
	var d := get_weapon_def()
	if int(d["mag"]) == 0 or d["name"] == "Knife":
		return
	var a := get_ammo()
	if a["mag"] >= int(d["mag"]) or a["reserve"] <= 0:
		return
	reload_timer = float(d["reload"])
	if is_player:
		sfx_local("reload")

func try_shoot(origin: Vector3, direction: Vector3, moving: bool = false, crouch: bool = false) -> bool:
	if not alive or fire_timer > 0.0 or reload_timer > 0.0:
		return false
	var d := get_weapon_def()
	var a := get_ammo()
	if String(d["name"]) == "Knife":
		# Melee slash: short-range cone hit, no bullet/tracer/ammo.
		fire_timer = 60.0 / float(d["rpm"])
		recoil_kick = float(d["recoil"])
		var game_k := CSGame.instance
		if game_k != null:
			game_k.sfx_at("shoot_knife", global_position, origin)
		_melee_slash(origin, direction.normalized())
		return true
	if a["mag"] <= 0:
		start_reload()
		return false
	fire_timer = 60.0 / float(d["rpm"])
	recoil_kick = float(d["recoil"])
	var spread := float(d["spread"])
	if moving:
		spread += float(d["move_spread"])
	if crouch:
		spread *= 0.55
	if scoped and d["scope"]:
		spread = 0.0012
	if is_player:
		spread = current_spread(crouch)
		bloom = minf(bloom + 0.003 + float(d["recoil"]) * 0.006, 0.035)
	var dir := direction.normalized()
	if spread > 0.0:
		dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	if d["name"] != "Knife":
		a["mag"] -= 1
		ammo[current] = a

	var game := CSGame.instance
	if game != null:
		game.sfx_at(String(d["sound"]), global_position, origin)
		if is_player:
			game.on_player_shot(float(d["recoil"]))

	# Hitscan against world (layer 1) and actors (layer 2)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * float(d["range"]), 1 | 2)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var end_pos := origin + dir * float(d["range"])
	var hit_actor: CSActor = null
	var headshot := false
	var normal := -dir
	var hit_world := false
	if hit.has("collider"):
		end_pos = hit["position"]
		normal = hit.get("normal", -dir)
		if hit["collider"] is CSActor:
			var target: CSActor = hit["collider"]
			if target.alive and target.team != team:
				hit_actor = target
				headshot = (end_pos.y - target.global_position.y) >= HEAD_THRESHOLD
		else:
			hit_world = true

	# Tracer starts near the weapon muzzle for readability
	var right := dir.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized()
	var muzzle := origin + right * 0.16 + Vector3(0, -0.14, 0) + dir * 0.6
	if game != null:
		game.spawn_tracer(muzzle, end_pos, Color(1.0, 0.85, 0.45) if team == 0 else Color(1.0, 0.62, 0.28),
			headshot, normal, hit_world, hit_actor != null)
	if hit_actor != null:
		var dmg := float(d["damage"])
		if headshot:
			var hm := float(d["head_mult"])
			if hit_actor.helmet:
				hm *= lerpf(0.65, 1.0, float(d["caps"]))
			dmg *= hm
		hit_actor.take_damage(dmg, self, headshot, end_pos)
		if is_player and game != null:
			game.show_hitmarker(headshot, not hit_actor.alive)
	return true

func current_spread(crouch: bool = false) -> float:
	## Player accuracy: standing still is precise, running, jumping and spraying are not.
	var d := get_weapon_def()
	if String(d["name"]) == "Knife":
		return 0.0
	var speed := Vector2(velocity.x, velocity.z).length()
	var move_k := clampf((speed - 1.2) / (MOVE_SPEED - 1.2), 0.0, 1.0)
	var air := 0.0 if is_on_floor() else 0.06
	if scoped and bool(d["scope"]):
		return 0.0012 + float(d["move_spread"]) * move_k + air
	var spread := float(d["spread"]) + float(d["move_spread"]) * move_k
	if crouch:
		spread *= 0.55
	return spread + bloom + air

func _melee_slash(origin: Vector3, fwd: Vector3) -> void:
	var game := CSGame.instance
	if game == null:
		return
	var best: CSActor = null
	var best_score := -2.0
	var best_head := false
	var reach := float(get_weapon_def()["range"]) + 0.25
	for a in game.actors:
		if a == self or not a.alive or a.team == team:
			continue
		var chest: Vector3 = a.global_position + Vector3(0, 1.05, 0)
		var head: Vector3 = a.global_position + Vector3(0, 1.58, 0)
		var to := chest - origin
		var dist := to.length()
		if dist > reach:
			continue
		var dot := to.normalized().dot(fwd)
		if dot < 0.30:
			continue
		if game.map != null and not game.map.line_of_sight(origin, chest):
			continue
		var score := dot - dist * 0.08
		if score > best_score:
			best_score = score
			best = a
			best_head = fwd.dot((head - origin).normalized()) > 0.975
	if best == null:
		return
	var d := get_weapon_def()
	var dmg := float(d["damage"])
	if best_head:
		dmg *= float(d["head_mult"])
	best.take_damage(dmg, self, best_head, origin)
	if is_player and game != null:
		game.show_hitmarker(best_head, not best.alive)

func take_damage(amount: float, attacker: CSActor, headshot: bool = false, from_pos: Vector3 = Vector3.ZERO) -> void:
	if not alive or amount <= 0.0:
		return
	var caps := float(attacker.get_weapon_def()["caps"]) if attacker != null else 0.0
	var final_dmg := amount
	if armor > 0 and (not headshot or helmet or caps >= 0.8):
		var absorbed := amount * (1.0 - caps) * 0.5
		armor = maxi(0, int(armor - absorbed))
		final_dmg -= absorbed
	health -= int(round(final_dmg))
	last_damage_from = from_pos if from_pos != Vector3.ZERO else (attacker.global_position if attacker != null else global_position)
	last_attacker = attacker
	if attacker != null and attacker.is_player:
		damage_dealt_to_player += maxi(0, int(round(final_dmg)))
	if is_player:
		sfx_local("hurt")
		var game := CSGame.instance
		if game != null:
			game.on_player_hurt(final_dmg, attacker, headshot)
	if health <= 0:
		health = 0
		_die(attacker, headshot)

func _die(killer: CSActor, headshot: bool) -> void:
	alive = false
	deaths += 1
	_collision.disabled = true
	scoped = false
	if _visual != null:
		# Ragdoll-ish collapse instead of popping out of existence.
		if _name_tag != null:
			_name_tag.visible = false
		var fall_dir := 1.0 if randf() < 0.5 else -1.0
		if headshot:
			fall_dir = 1.0
		_death_tween = create_tween()
		# knees buckle first, then the body topples
		_death_tween.tween_property(_visual, "position:y", -0.28, 0.2).set_ease(Tween.EASE_IN)
		for leg in [_leg_l, _leg_r]:
			var bend := randf_range(0.5, 0.9)
			_death_tween.parallel().tween_property(leg, "rotation:x", bend, 0.2)
			_death_tween.parallel().tween_property(leg.get_node("Knee"), "rotation:x", -bend * 1.8, 0.2)
		_death_tween.tween_property(_visual, "rotation:x", 1.52 * fall_dir, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_death_tween.parallel().tween_property(_visual, "rotation:z", randf_range(-0.25, 0.25), 0.4)
		_death_tween.parallel().tween_property(_visual, "position:y", 0.14, 0.4).set_ease(Tween.EASE_IN)
		for leg in [_leg_l, _leg_r]:
			_death_tween.parallel().tween_property(leg, "rotation:x", randf_range(-0.15, 0.25), 0.4)
			_death_tween.parallel().tween_property(leg.get_node("Knee"), "rotation:x", randf_range(-0.5, -0.1), 0.4)
		_drop_gun()
	var game := CSGame.instance
	if game != null:
		game.on_actor_died(self, killer, headshot)
	if killer != null:
		killer.kills += 1
		if killer.is_player:
			killer.money = mini(killer.money + 300, 16000)

# ---------- Procedural humanoid model ----------

func _build_bot_visual() -> void:
	var ct := team == 0
	_visual = Node3D.new()
	_visual.name = "BotVisual"
	CSCharacterModel.build(self)

	# Name plate above the head (colored by team, hidden by walls).
	_name_tag = Label3D.new()
	_name_tag.text = display_name
	_name_tag.font_size = 44
	_name_tag.pixel_size = 0.0022
	_name_tag.modulate = Color(0.58, 0.82, 1.0) if ct else Color(1.0, 0.72, 0.42)
	_name_tag.outline_size = 10
	_name_tag.outline_modulate = Color(0, 0, 0, 0.85)
	_name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_tag.position = Vector3(0, 2.10, 0)
	_visual.add_child(_name_tag)

	add_child(_visual)
	_refresh_world_gun()

func _refresh_world_gun() -> void:
	if _gun_holder == null or not is_instance_valid(_gun_holder):
		return
	for c in _gun_holder.get_children():
		_gun_holder.remove_child(c)
		c.queue_free()
	var gun := CSWeapons.build_world_gun(current)
	_gun_holder.add_child(gun)
	var rifle := not (current in ["usp", "glock", "deagle", "knife"])
	if not rifle:
		gun.rotation_degrees = Vector3(0, 0, 0)
		gun.position = Vector3(0, 0, 0)

func set_aim_pitch(angle: float) -> void:
	_aim_pitch_target = clampf(angle, -0.5, 0.5)

func _animate_visual(delta: float) -> void:
	if _visual == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	var ratio := clampf(speed / MOVE_SPEED, 0.0, 1.0)
	if ratio > 0.05 and is_on_floor():
		var prev_step := floorf(_walk_phase / PI)
		_walk_phase += delta * (6.0 + speed * 1.35)
		if floorf(_walk_phase / PI) != prev_step and speed > 3.5:
			_enemy_footstep()
		var swing := sin(_walk_phase) * 0.62 * ratio
		if _leg_l != null:
			_leg_l.rotation.x = swing
		if _leg_r != null:
			_leg_r.rotation.x = -swing
		_bend_knee(_leg_l, -maxf(0.0, cos(_walk_phase)) * 1.0 * ratio)
		_bend_knee(_leg_r, -maxf(0.0, -cos(_walk_phase)) * 1.0 * ratio)
		_visual.position.y = absf(sin(_walk_phase)) * 0.028 * ratio
		_visual.rotation.z = sin(_walk_phase) * 0.025 * ratio
	else:
		_bend_knee(_leg_l, 0.0)
		_bend_knee(_leg_r, 0.0)
		if _leg_l != null:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		if _leg_r != null:
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		_visual.position.y = lerpf(_visual.position.y, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		_visual.rotation.z = lerpf(_visual.rotation.z, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	if _upper != null:
		_aim_pitch = lerpf(_aim_pitch, _aim_pitch_target, clampf(delta * 9.0, 0.0, 1.0))
		_upper.rotation.x = _aim_pitch
		_upper.position.y = 1.0 + absf(sin(_walk_phase)) * 0.018 * ratio

func _drop_gun() -> void:
	var game := CSGame.instance
	if game == null or _gun_holder == null:
		return
	_gun_holder.visible = false
	var gun := CSWeapons.build_world_gun(current)
	game.effects_root.add_child(gun)
	gun.global_transform = _gun_holder.global_transform
	var floor_y := global_position.y + 0.05
	var tw := gun.create_tween().set_parallel(true)
	tw.tween_property(gun, "position:y", floor_y, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(gun, "rotation", Vector3(0, gun.rotation.y + randf_range(-1.5, 1.5), PI * 0.5), 0.45)
	tw.chain().tween_interval(8.0)
	tw.chain().tween_callback(gun.queue_free)

func _bend_knee(leg: Node3D, angle: float) -> void:
	if leg != null:
		var knee := leg.get_node_or_null("Knee") as Node3D
		if knee != null:
			knee.rotation.x = angle

func _enemy_footstep() -> void:
	var game := CSGame.instance
	if game == null or game.player == null or team == game.player.team:
		return
	var ear: Vector3 = game.player.global_position
	if game.player.camera != null and is_instance_valid(game.player.camera):
		ear = game.player.camera.global_position  # follows the spectated actor too
	if global_position.distance_to(ear) < 18.0:
		game.sfx_at("footstep", global_position, ear, 0.45)

func sfx_local(sfx_name: String, vol: float = 0.9) -> void:
	var mgr := get_node_or_null("/root/SFX")
	if mgr != null:
		mgr.play(sfx_name, vol)
