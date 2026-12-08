class_name Skater
extends RigidBody3D

const PENALTY_STATES = ["entering_penalty", "in_penalty", "leaving_penalty", "return_from_penalty"]
const SKATER_RADIUS: float = 0.44
const SKATER_HEIGHT: float = 1.75

@export var ghost: Ghost
var ai: Ghost
@export var home_team: bool = true
@export var stats: Stats.ClassTypes = Stats.ClassTypes.MEDIUM
@export var jersey_number: int = 0
@export var skater_name: String = ""

var statbook: Stats.StatBlock = null
var visual: SkaterVisual3D = null
var stick: Stick3D = null

var counter: int = 0
var rammed: bool = false
var charging: bool = false
var sprinting: bool = false
var knocked_over: int = 0
var was_knocked_over: bool = false
var checking: int = 0
var holding: int = 0
var swapping: int = 0
var puck: Puck = null # non-null while controlled by an Auto-Stick player

var last_move: Vector3 = Vector3.RIGHT
var facing_dir: Vector3 = Vector3.RIGHT
var visual_yaw: float = 0.0
var scrape_counter: int = 0

var initial_position: Vector3 = Vector3.ZERO
var base_initial_position: Vector3 = Vector3.ZERO
var needs_reset: bool = false
var anim_state: String = ""
var celebrating: bool = false
var health: float = 100.0

var grabbed_skater: Skater = null
var replay_grab_target: Skater = null

var penalty_time: float = 0.0
var is_major_penalty: bool = false
var needs_penalty_reset: bool = false
var ot_benched: bool = false
var morale_boost_timer: float = 0.0
var fight_heat: Dictionary = {}
var fight_spectate_target: Vector3 = Vector3.ZERO
var fight_anim_override: String = ""
var fight_frame_override: int = -1
var fight_flip_override: int = 0

var damage_flash_timer: float = 0.0
var damage_flash_color: Color = Color.WHITE
var current_alpha: float = 1.0

var skater_slot_index: int = -1
var skater_variants: Array = []
var active_variant_index: int = 0
var swapped_this_shift: bool = false
var active_bench: Node = null
var pass_call_target: Skater = null
var pass_call_timer: float = 0.0


func _ready() -> void:
	add_to_group("skaters")
	initial_position = Vector3(global_position.x, 0.0, global_position.z)
	base_initial_position = initial_position
	global_position = initial_position

	collision_layer = 4
	collision_mask = 15 # Ice/Boards(1) | Pucks(2) | Skaters(4) | Goalies(8)
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	contact_monitor = true
	max_contacts_reported = 6
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 1.85

	var phys := PhysicsMaterial.new()
	phys.friction = 0.15
	phys.bounce = 0.35
	physics_material_override = phys

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = SKATER_RADIUS
		cap.height = SKATER_HEIGHT
		col.shape = cap
		col.position = Vector3(0.0, SKATER_HEIGHT * 0.5, 0.0)
		add_child(col)

	var team_index: int = Globals.home_team_index if home_team else Globals.away_team_index
	var team_data: Dictionary = StatBook.TEAMS[team_index]
	var index: int = get_index()
	skater_slot_index = index
	if index >= 0 and index < team_data["composition"].size():
		stats = team_data["composition"][index]
	statbook = StatBook.Classes[stats]
	mass = statbook.weight * 60.0
	health = statbook.max_health

	facing_dir = Vector3(1.0, 0.0, 0.0) if home_team else Vector3(-1.0, 0.0, 0.0)
	visual_yaw = atan2(facing_dir.x, facing_dir.z)

	# Build 3D skater visual
	visual = SkaterVisual3D.new()
	visual.name = "Visual3D"
	add_child(visual)
	var colors: Dictionary = Globals.get_team_colors(team_index, home_team)
	var logo_tex: Texture2D = Globals.get_team_logo_texture(team_index)
	visual.build(colors, logo_tex, false)
	visual.apply_class_proportions(stats)
	visual.rotation.y = visual_yaw

	skater_variants = Globals.get_skater_variants(team_index, index)
	active_variant_index = 0
	if skater_variants.is_empty():
		var fallback_profile: Dictionary = Globals.get_goalie_profile(team_index)
		if not fallback_profile.is_empty():
			skater_variants = [fallback_profile]
	apply_active_appearance()

	# Build 3D physical hockey stick
	stick = Stick3D.new()
	stick.name = "Stick3D"
	stick.owner_skater = self
	stick.set_team_accent(colors.get("sleeve", colors.get("helmet", Color.BLUE)))
	add_child(stick)
	var init_ang: float = 0.0 if home_team else PI
	stick.snap_to_angle(init_ang, Stick3D.DEFAULT_REACH)

	if Globals.manager != null and not Globals.manager.is_practice:
		ai = preload("res://objects/skaters/ai.tscn").instantiate()
		add_child(ai)


func apply_active_appearance() -> void:
	if skater_variants.is_empty() or visual == null:
		return
	var profile: Dictionary = skater_variants[active_variant_index % skater_variants.size()]
	jersey_number = visual.apply_profile(profile)
	skater_name = str(profile.get("name", "Skater #%d" % jersey_number))


func get_team_index() -> int:
	return Globals.home_team_index if home_team else Globals.away_team_index


func get_skater_display() -> String:
	var n: String = skater_name if skater_name != "" else ("Skater #%d" % jersey_number)
	return "#%d %s" % [jersey_number, n]


func get_jersey_color() -> Color:
	var colors: Dictionary = Globals.get_team_colors(get_team_index(), home_team)
	return colors.get("jersey", Globals.home_color if home_team else Globals.away_color)


func get_player_name() -> String:
	var current_name: String = "Home AI" if home_team else "Away AI"
	if ghost:
		current_name = ghost.name
	return current_name


func is_in_penalty() -> bool:
	return anim_state in PENALTY_STATES


func is_out_of_play() -> bool:
	return is_in_penalty() or ot_benched


func set_stick_control(world_angle: float, reach: float, loft: float, lift: float = 0.0) -> void:
	if stick == null:
		return
	stick.target_angle = world_angle
	stick.target_reach = clampf(reach, Stick3D.MIN_REACH, Stick3D.MAX_REACH)
	stick.target_loft = clampf(loft, 0.0, 1.0)
	stick.target_lift = clampf(lift, 0.0, 1.0)


func request_pass_to(teammate: Skater) -> void:
	pass_call_target = teammate
	pass_call_timer = 1.6


func drop_puck(cooldown: float = 0.40) -> void:
	if puck != null and is_instance_valid(puck):
		if puck.posessor == self:
			puck.release_posessor(cooldown)
	puck = null
	charging = false


func shoot_auto(dir: Vector3, power: float, inaccuracy_modifier: float = 1.0) -> void:
	if knocked_over > Globals.ticks or checking > Globals.ticks or is_in_penalty():
		return
	if puck == null or not is_instance_valid(puck) or puck.posessor != self:
		return
	var shot_dir_xz := Vector3(dir.x, 0.0, dir.z)
	if shot_dir_xz.length_squared() < 0.001:
		shot_dir_xz = Vector3(facing_dir.x, 0.0, facing_dir.z)
	if shot_dir_xz.length_squared() < 0.001:
		shot_dir_xz = Vector3(1.0 if home_team else -1.0, 0.0, 0.0)
	shot_dir_xz = shot_dir_xz.normalized()

	var spread: float = 0.0
	if statbook != null:
		spread = inaccuracy_modifier * statbook.shot_variance * 0.55 * randf_range(-1.0, 1.0)
	shot_dir_xz = shot_dir_xz.rotated(Vector3.UP, spread).normalized()

	var power_clamped: float = clampf(power, 0.0, 1.0)
	var snap_p: float = statbook.snap_power if statbook != null else 0.3
	var shot_p: float = statbook.shot_power if statbook != null else 1.0
	var speed_factor: float = (snap_p + (1.0 - snap_p) * power_clamped) * shot_p
	var base_speed: float = clampf(17.5 * speed_factor, 5.5, 22.0)
	var fwd_carry: float = maxf(0.0, Vector3(linear_velocity.x, 0.0, linear_velocity.z).dot(shot_dir_xz)) * 0.18
	var out_speed: float = clampf(base_speed + fwd_carry, 5.5, 23.5)

	var vy: float = 0.25
	if power_clamped >= 0.33:
		vy = lerpf(0.55, 2.75, (power_clamped - 0.33) / 0.67)
	else:
		vy = lerpf(0.12, 0.45, power_clamped / 0.33)

	var puck_pos: Vector3 = puck.global_position
	var shot_vel := Vector3(shot_dir_xz.x * out_speed, vy, shot_dir_xz.z * out_speed)
	puck.launch_auto_shot(self, shot_vel, false)
	charging = false

	if power_clamped < 0.33:
		Globals.play_sound_at("HitSlow", puck_pos, true)
	elif power_clamped < 0.90:
		Globals.play_sound_at("HitMedium", puck_pos, true)
	else:
		Globals.play_sound_at("HitFast", puck_pos, true)

	if Globals.manager != null:
		Globals.manager.spawn_ice_spray(puck_pos + Vector3(0.0, 0.06, 0.0), shot_dir_xz, int(lerpf(6.0, 16.0, power_clamped)), lerpf(2.2, 4.6, power_clamped))
		if ghost != null and Globals.manager.has_method("add_camera_shake"):
			Globals.manager.add_camera_shake(lerpf(0.05, 0.22, power_clamped))


func pass_auto(dir: Vector3, power: float = 0.5, receiver: Skater = null) -> void:
	if knocked_over > Globals.ticks or checking > Globals.ticks or is_in_penalty():
		return
	if puck == null or not is_instance_valid(puck) or puck.posessor != self:
		return
	var pass_dir_xz := Vector3(dir.x, 0.0, dir.z)
	if pass_dir_xz.length_squared() < 0.001:
		pass_dir_xz = Vector3(facing_dir.x, 0.0, facing_dir.z)
	if pass_dir_xz.length_squared() < 0.001:
		pass_dir_xz = Vector3(1.0 if home_team else -1.0, 0.0, 0.0)
	pass_dir_xz = pass_dir_xz.normalized()

	var snap_p: float = statbook.snap_power if statbook != null else 0.3
	var shot_p: float = statbook.shot_power if statbook != null else 1.0
	var pass_speed: float = clampf(15.5 * (snap_p + (1.0 - snap_p) * clampf(power, 0.0, 1.0)) * shot_p, 9.5, 16.0)

	var puck_pos: Vector3 = puck.global_position
	var shot_puck: Puck = puck
	shot_puck.launch_auto_shot(self, Vector3(pass_dir_xz.x * pass_speed, 0.08, pass_dir_xz.z * pass_speed), true)
	shot_puck.set_intended_pass(receiver, self)
	charging = false
	Globals.play_sound_at("HitSlow", puck_pos, true)
	if Globals.manager != null:
		Globals.manager.spawn_ice_spray(puck_pos + Vector3(0.0, 0.06, 0.0), pass_dir_xz, 6, 2.2)


func set_ot_benched(benched: bool) -> void:
	ot_benched = benched
	visible = not benched
	if stick:
		stick.set_stick_active(not benched)
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col:
		col.set_deferred("disabled", benched)
	set_deferred("freeze", benched)
	if benched:
		release_grab()
		drop_puck(0.0)
		sprinting = false
		linear_velocity = Vector3.ZERO
	else:
		current_alpha = 1.0
		if visual:
			visual.set_modulate_color(Color.WHITE)


func release_from_penalty_early() -> void:
	if not is_in_penalty() or is_major_penalty:
		return
	penalty_time = 0.0
	is_major_penalty = false
	if anim_state == "entering_penalty" or anim_state == "in_penalty":
		anim_state = "leaving_penalty"


func finish_expired_penalty() -> void:
	if not is_in_penalty() or penalty_time > 0.0:
		return
	penalty_time = 0.0
	is_major_penalty = false
	needs_penalty_reset = false
	needs_reset = false
	anim_state = ""
	current_alpha = 1.0
	if visual:
		visual.set_modulate_color(Color.WHITE)


func grant_morale_boost(duration: float = 15.0) -> void:
	morale_boost_timer = maxf(morale_boost_timer, duration)
	if statbook != null:
		health = statbook.max_health


func add_fight_heat(opponent: Skater, amount: float) -> float:
	if opponent == null or opponent == self or opponent.home_team == home_team:
		return 0.0
	var opp_id: int = opponent.get_instance_id()
	var my_id: int = get_instance_id()
	var next_val: float = float(fight_heat.get(opp_id, 0.0)) + amount
	fight_heat[opp_id] = next_val
	opponent.fight_heat[my_id] = float(opponent.fight_heat.get(my_id, 0.0)) + amount
	return maxf(next_val, float(opponent.fight_heat[my_id]))


func start_bench_swap(bench: Node = null) -> void:
	anim_state = "swapping"
	swapping = 0
	swapped_this_shift = false
	active_bench = bench
	if statbook:
		health = statbook.max_health


func toggle_skater_variant() -> void:
	if skater_variants.size() < 2:
		return
	active_variant_index = 1 - active_variant_index
	apply_active_appearance()
	if active_bench != null and is_instance_valid(active_bench) and active_bench.has_method("set_bench_skater_profile"):
		var bench_variant_index: int = 1 - active_variant_index
		active_bench.set_bench_skater_profile(skater_slot_index, skater_variants[bench_variant_index])


func home() -> void:
	needs_reset = true
	drop_puck(0.0)
	if statbook:
		health = statbook.max_health
	penalty_time = 0.0
	is_major_penalty = false
	holding = 0
	sprinting = false
	celebrating = false
	fight_anim_override = ""
	fight_frame_override = -1
	fight_flip_override = 0
	knocked_over = 0
	was_knocked_over = false
	release_grab()
	current_alpha = 1.0
	if visual:
		visual.set_modulate_color(Color.WHITE)


func penalty(duration: float, major: bool = false) -> void:
	var current_name: String = get_player_name()
	if not Globals.penalty_stats.has(current_name):
		Globals.penalty_stats[current_name] = 0
	Globals.penalty_stats[current_name] += 1
	Globals.record_skater_stat(get_team_index(), home_team, jersey_number, skater_name, "penalties", 1)

	penalty_time = duration
	is_major_penalty = major
	anim_state = "entering_penalty"
	damage_flash_timer = 0.0
	fight_anim_override = ""
	fight_frame_override = -1
	fight_flip_override = 0
	checking = 0
	sprinting = false
	holding = 0
	drop_puck(0.0)
	release_grab()


func release_grab() -> void:
	grabbed_skater = null
	holding = 0


func get_grabbed_skater() -> Skater:
	if grabbed_skater != null and is_instance_valid(grabbed_skater) and not grabbed_skater.is_out_of_play():
		return grabbed_skater
	grabbed_skater = null
	return null


func do_grab(_is_just_pressed: bool = true) -> void:
	if is_out_of_play() or anim_state == "fighting" or anim_state == "fight_spectate":
		return
	holding = 1
	if get_grabbed_skater() != null:
		return
	if knocked_over <= Globals.ticks:
		for s in get_tree().get_nodes_in_group("skaters"):
			if s is Skater and s != self and not s.is_out_of_play():
				if global_position.distance_to(s.global_position) < 2.1:
					grabbed_skater = s
					s.take_damage(0.0, Color.DIM_GRAY)
					if s.home_team != home_team:
						add_fight_heat(s, 14.0)
					Globals.play_sound_at("Grab", global_position)
					if ghost != null and Globals.manager != null and Globals.manager.has_method("add_camera_shake"):
						Globals.manager.add_camera_shake(0.12)
					break


func do_check() -> void:
	if is_out_of_play() or anim_state == "fighting" or anim_state == "fight_spectate":
		return
	if checking <= Globals.ticks and knocked_over <= Globals.ticks:
		checking = Globals.ticks + 22

		var current_name: String = get_player_name()
		if not Globals.check_stats.has(current_name):
			Globals.check_stats[current_name] = 0
		Globals.check_stats[current_name] += 1

		var nearest: Node3D = null
		var min_dist: float = INF
		var skaters := get_tree().get_nodes_in_group("skaters")
		var referees := get_tree().get_nodes_in_group("referees")
		var targets: Array = skaters + referees
		for t in targets:
			if t == self or not (t is Node3D):
				continue
			if t is Skater and t.is_out_of_play():
				continue
			var is_opp: bool = true
			if "home_team" in t:
				is_opp = (t.home_team != home_team)
			if is_opp:
				var d: float = global_position.distance_to(t.global_position)
				if d < min_dist and d < 4.5:
					min_dist = d
					nearest = t

		var lunge_dir: Vector3 = facing_dir
		if nearest != null:
			var diff: Vector3 = nearest.global_position - global_position
			diff.y = 0.0
			if diff.length_squared() > 0.001:
				lunge_dir = diff.normalized()
		elif last_move.length_squared() > 0.001:
			lunge_dir = last_move.normalized()

		apply_central_impulse(lunge_dir * mass * 5.6)

		var hit_target: bool = false
		var fight_started: bool = false
		for t in targets:
			if t == self or not (t is Node3D):
				continue
			if t is Skater and t.is_out_of_play():
				continue
			if global_position.distance_to(t.global_position) < 2.2:
				var was_grabbing: bool = (grabbed_skater == t)
				var dmg: float = statbook.check_damage * randf_range(0.8, 1.2)
				if was_grabbing:
					dmg *= 1.5
				var downed_before: bool = ("knocked_over" in t and t.knocked_over > Globals.ticks)
				if t.has_method("take_damage"):
					t.take_damage(dmg)
				if t is Skater:
					t.release_grab()
					t.drop_puck(0.45)

				if not Globals.hit_stats.has(current_name):
					Globals.hit_stats[current_name] = 0
				Globals.hit_stats[current_name] += 1
				Globals.record_skater_stat(get_team_index(), home_team, jersey_number, skater_name, "hits", 1)

				if not downed_before and "knocked_over" in t and t.knocked_over > Globals.ticks:
					if not Globals.down_stats.has(current_name):
						Globals.down_stats[current_name] = 0
					Globals.down_stats[current_name] += 1
					Globals.record_skater_stat(get_team_index(), home_team, jersey_number, skater_name, "downs", 1)

				var kb_dir: Vector3 = t.global_position - global_position
				kb_dir.y = 0.0
				kb_dir = kb_dir.normalized() if kb_dir.length_squared() > 0.001 else lunge_dir
				if t is RigidBody3D:
					var m_ratio: float = clampf(mass / maxf(t.mass, 1.0), 0.6, 1.8)
					t.apply_central_impulse(kb_dir * t.mass * (4.5 + dmg * 0.09) * m_ratio)
				hit_target = true

				if t is Skater and t.home_team != home_team and not fight_started and t.knocked_over <= Globals.ticks:
					var heat_gain: float = 35.0 if was_grabbing else 22.0
					if stats == Stats.ClassTypes.HEAVY or t.stats == Stats.ClassTypes.HEAVY:
						heat_gain += 10.0
					var total_heat: float = add_fight_heat(t, heat_gain)
					if Globals.manager != null and Globals.manager.has_method("try_start_fight"):
						if Globals.manager.try_start_fight(self, t, total_heat, was_grabbing):
							fight_started = true
							break
				elif t is Referee and not fight_started and not downed_before:
					if Globals.manager != null and Globals.manager.has_method("try_start_ref_fight"):
						if Globals.manager.try_start_ref_fight(self, t):
							fight_started = true
							break

		if hit_target:
			Globals.play_sound_at("Check", global_position)
			if ghost != null and Globals.manager != null and Globals.manager.has_method("add_camera_shake"):
				Globals.manager.add_camera_shake(0.28)
		else:
			Globals.play_sound_at("CheckMiss", global_position)

		if fight_started:
			return

		for ref in referees:
			if ref.has_method("is_in_cone") and ref.is_in_cone(global_position):
				if randf() < 0.30:
					if Globals.manager != null and Globals.manager.has_method("call_penalty_on_skater"):
						Globals.manager.call_penalty_on_skater(self, ref, 30.0)
					else:
						penalty(30.0)
					break


func take_damage(damage: float, color: Color = Color(1.0, 0.25, 0.25)) -> void:
	if knocked_over > Globals.ticks or is_in_penalty():
		return
	if grabbed_skater != null and randf() < 0.3333:
		release_grab()
	health -= damage
	damage_flash_color = color
	damage_flash_timer = 0.28
	if health <= 0.0:
		health = 0.0
		knocked_over = Globals.ticks + 120
		was_knocked_over = true
		checking = 0
		sprinting = false
		drop_puck(0.45)
		release_grab()


func impulse(dx: float, dz: float) -> void:
	if knocked_over > Globals.ticks or checking > Globals.ticks or is_in_penalty():
		return
	var input_vec := Vector3(dx, 0.0, dz)
	if input_vec.length_squared() > 1.0:
		input_vec = input_vec.normalized()
	last_move = input_vec
	if input_vec.length_squared() > 0.01:
		counter += 1
		facing_dir = facing_dir.lerp(input_vec.normalized(), 0.28).normalized()

	var speed_mult: float = 1.26 if (sprinting and health > 1.0 and anim_state == "") else 1.0
	if morale_boost_timer > 0.0 and anim_state == "":
		speed_mult *= 1.12

	# Map statbook.speed (~7..8.5) to crisp 3D skating acceleration (top speed ~9.5..12.5 m/s)
	var base_accel: float = (statbook.speed / 7.5) * 23.0 * speed_mult
	apply_central_force(input_vec * mass * base_accel)

	# Hockey stop ice spray when carving sharply opposite velocity
	var horiz_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	if horiz_vel.length() > 4.5 and input_vec.length() > 0.5:
		if horiz_vel.normalized().dot(input_vec.normalized()) < -0.55 and Globals.ticks > scrape_counter:
			scrape_counter = Globals.ticks + 22
			# Extra edge braking bite!
			apply_central_force(-horiz_vel.normalized() * mass * 10.0)
			if Globals.manager != null:
				Globals.manager.spawn_ice_spray(global_position + Vector3(0.0, 0.08, 0.0), horiz_vel.normalized(), 10, 3.8)


func _physics_process(delta: float) -> void:
	if Globals.manager != null and Globals.manager.is_replay:
		return
	if ot_benched:
		if stick:
			stick.set_stick_active(false)
		return

	if puck != null and (not is_instance_valid(puck) or puck.posessor != self):
		puck = null
	if rammed:
		rammed = false
		drop_puck(0.45)
	if puck != null and (anim_state != "" or ghost == null):
		drop_puck(0.0)

	if pass_call_timer > 0.0:
		pass_call_timer = maxf(0.0, pass_call_timer - delta)
		if pass_call_timer <= 0.0:
			pass_call_target = null

	if morale_boost_timer > 0.0:
		morale_boost_timer = maxf(0.0, morale_boost_timer - delta)

	if not fight_heat.is_empty():
		var expired_heat: Array = []
		for k in fight_heat:
			fight_heat[k] = float(fight_heat[k]) - delta * 4.0
			if float(fight_heat[k]) <= 0.0:
				expired_heat.append(k)
		for k in expired_heat:
			fight_heat.erase(k)

	if was_knocked_over and knocked_over <= Globals.ticks:
		was_knocked_over = false
		health = randf_range(0.05, 0.25) * statbook.max_health

	var is_actively_sprinting: bool = sprinting and health > 1.0 and knocked_over <= Globals.ticks and checking <= Globals.ticks and not charging and anim_state == ""
	if is_actively_sprinting:
		health = maxf(1.0, health - delta * 15.0 * statbook.weight * statbook.weight)
	elif not sprinting and knocked_over <= Globals.ticks and health < statbook.max_health:
		var regen_rate: float = 24.0 if morale_boost_timer > 0.0 else 15.0
		health = minf(statbook.max_health, health + delta * regen_rate)

	# Grab spring tug between skater and grabbed opponent
	var held: Skater = get_grabbed_skater()
	if held != null:
		var diff_g: Vector3 = held.global_position - global_position
		diff_g.y = 0.0
		var dist_g: float = diff_g.length()
		if dist_g > 3.6:
			release_grab()
		elif dist_g > 1.1:
			var pull_dir: Vector3 = diff_g / dist_g
			var force_mag: float = (dist_g - 1.1) * 900.0
			apply_central_force(pull_dir * force_mag)
			held.apply_central_force(-pull_dir * force_mag)

	# State machine
	var stick_can_collide: bool = false
	var show_stick: bool = true

	if anim_state == "fighting":
		linear_damp = 0.2
		show_stick = false
	elif anim_state == "fight_spectate":
		var diff_spec: Vector3 = fight_spectate_target - global_position
		diff_spec.y = 0.0
		if diff_spec.length() > 0.8:
			var d_n: Vector3 = diff_spec.normalized()
			impulse(d_n.x * 0.65, d_n.z * 0.65)
		else:
			linear_velocity = linear_velocity.lerp(Vector3.ZERO, 0.2)
	elif is_in_penalty():
		show_stick = false
		if anim_state == "entering_penalty":
			linear_velocity = Vector3(0.0, 0.0, 3.0)
			current_alpha = maxf(0.0, current_alpha - delta * 1.5)
			if current_alpha <= 0.0:
				anim_state = "in_penalty"
				needs_penalty_reset = true
		elif anim_state == "in_penalty":
			current_alpha = minf(1.0, current_alpha + delta * 2.0)
			if penalty_time > 0.0:
				if Globals.manager and Globals.manager.anim_manager:
					if Globals.manager.anim_manager.current_phase == AnimationManager.Phase.PLAYING:
						penalty_time -= delta
				else:
					penalty_time -= delta
				if penalty_time <= 0.0:
					anim_state = "leaving_penalty"
		elif anim_state == "leaving_penalty":
			var can_leave: bool = Globals.manager == null or Globals.manager.is_practice or Globals.manager.anim_manager == null or Globals.manager.anim_manager.current_phase == AnimationManager.Phase.PLAYING
			if can_leave:
				linear_velocity = Vector3(0.0, 0.0, -3.0)
				current_alpha = maxf(0.0, current_alpha - delta * 1.5)
				if current_alpha <= 0.0:
					anim_state = "return_from_penalty"
					needs_reset = true
			else:
				linear_velocity = Vector3.ZERO
		elif anim_state == "return_from_penalty":
			var can_return: bool = Globals.manager == null or Globals.manager.is_practice or Globals.manager.anim_manager == null or Globals.manager.anim_manager.current_phase == AnimationManager.Phase.PLAYING
			if can_return:
				current_alpha = minf(1.0, current_alpha + delta * 2.0)
				if current_alpha >= 1.0:
					anim_state = ""
	elif anim_state == "skating_around":
		if randf() < 0.05:
			impulse(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		var diff_a: Vector3 = initial_position - global_position
		diff_a.y = 0.0
		if diff_a.length() > 12.0:
			var dn: Vector3 = diff_a.normalized()
			impulse(dn.x, dn.z)
	elif anim_state == "skating_circle" or anim_state == "skating_figure8":
		var time_offset: float = float(get_instance_id() % 1000)
		var t_val: float = (float(Globals.ticks) + time_offset) / 60.0
		var t_dir: Vector3 = Vector3(cos(t_val), 0.0, sin(t_val)) if anim_state == "skating_circle" else Vector3(cos(t_val), 0.0, sin(t_val * 2.0) * 0.8)
		impulse(t_dir.x * 0.7, t_dir.z * 0.7)
		var diff_c: Vector3 = initial_position - global_position
		diff_c.y = 0.0
		if diff_c.length() > 15.0:
			var dn: Vector3 = diff_c.normalized()
			impulse(dn.x, dn.z)
	elif anim_state == "skating_out":
		var target_z: float = -Globals.RINK_HALF_WIDTH - 4.0
		var diff_z: float = target_z - global_position.z
		if absf(diff_z) > 0.5:
			impulse(0.0, signf(diff_z) * 0.8)
		if global_position.z < -Globals.RINK_HALF_WIDTH + 3.0:
			current_alpha = maxf(0.0, current_alpha - delta)
	elif anim_state == "swapping":
		swapping += 1
		if swapping < 45:
			current_alpha = maxf(0.0, current_alpha - delta * 1.4)
			impulse(0.0, -0.3)
		else:
			if not swapped_this_shift:
				swapped_this_shift = true
				toggle_skater_variant()
			current_alpha = minf(1.0, current_alpha + delta * 1.4)
			impulse(0.0, 0.35)
		if swapping > 90:
			swapping = 0
			swapped_this_shift = false
			active_bench = null
			current_alpha = 1.0
			anim_state = ""
	elif anim_state == "lerping":
		var diff_l: Vector3 = initial_position - global_position
		diff_l.y = 0.0
		if diff_l.length() > 0.25:
			facing_dir = diff_l.normalized()
	elif anim_state == "face_off":
		# Skaters stay positioned at the faceoff spot, while controlling their 3D stick manually to win the draw!
		var p: Puck = Globals.get_closest_active_puck(global_position)
		if p != null:
			var to_p: Vector3 = p.global_position - global_position
			to_p.y = 0.0
			if to_p.length_squared() > 0.01:
				facing_dir = to_p.normalized()
			# Allow human or AI stick control during faceoff!
			if ghost and ghost.has_method("handle_faceoff_stick"):
				ghost.handle_faceoff_stick(delta, self, p)
			elif ai and ai.has_method("handle_faceoff_stick"):
				ai.handle_faceoff_stick(delta, self, p)
			stick_can_collide = (not p.freeze)
	elif ghost:
		ghost.handle(delta, self)
		stick_can_collide = (knocked_over <= Globals.ticks)
	elif ai:
		ai.handle(delta, self)
		stick_can_collide = (knocked_over <= Globals.ticks)
	elif anim_state == "":
		stick_can_collide = (knocked_over <= Globals.ticks)

	if anim_state != "fighting":
		linear_damp = 1.85

	# Step 3D stick physics first so hand grip targets are fresh for this frame!
	var stick_active: bool = false
	if stick:
		stick_active = show_stick and visible and not is_out_of_play() and knocked_over <= Globals.ticks
		stick.set_stick_active(stick_active)
		if stick_active:
			stick.step_physics(delta, ghost != null, stick_can_collide)

	# Smoothly orient 3D visual body
	if visual:
		var target_yaw: float = visual_yaw
		if anim_state == "fighting" and fight_flip_override != 0:
			target_yaw = PI * 0.5 if fight_flip_override > 0 else -PI * 0.5
		elif facing_dir.length_squared() > 0.01:
			target_yaw = atan2(facing_dir.x, facing_dir.z)
		visual_yaw = lerp_angle(visual_yaw, target_yaw, clampf(delta * 12.0, 0.0, 1.0))
		visual.rotation.y = visual_yaw

		# Compute stick angle relative to skater facing for arm animation
		var stick_rel_angle: float = 0.0
		if stick:
			var body_xz_ang: float = atan2(facing_dir.z, facing_dir.x)
			stick_rel_angle = wrapf(stick.current_angle - body_xz_ang, -PI, PI)
			visual.set_stick_hand_targets(stick_active, stick.top_hand_world, stick.bottom_hand_world)
		else:
			visual.set_stick_hand_targets(false)

		var horiz_spd: float = Vector2(linear_velocity.x, linear_velocity.z).length()
		visual.animate(
			delta,
			horiz_spd,
			anim_state,
			stick_rel_angle,
			knocked_over > Globals.ticks,
			checking > Globals.ticks,
			celebrating and not is_in_penalty(),
			fight_anim_override
		)

		if damage_flash_timer > 0.0:
			damage_flash_timer = maxf(0.0, damage_flash_timer - delta)
			var c := Color(damage_flash_color.r, damage_flash_color.g, damage_flash_color.b, current_alpha)
			visual.set_modulate_color(c)
		else:
			visual.set_modulate_color(Color(1.0, 1.0, 1.0, current_alpha))


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if ot_benched:
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		return

	# Always pin skater to ice plane y = 0
	var trans: Transform3D = state.transform
	if absf(trans.origin.y) > 0.001:
		trans.origin.y = 0.0
		state.transform = trans
	state.linear_velocity.y = 0.0
	state.angular_velocity = Vector3.ZERO

	if anim_state == "fighting":
		return

	if (anim_state == "lerping" or anim_state == "face_off") and penalty_time <= 0.0:
		trans = state.transform
		trans.origin = trans.origin.lerp(initial_position, 0.08)
		trans.origin.y = 0.0
		state.transform = trans
		state.linear_velocity = Vector3.ZERO
		current_alpha = minf(1.0, current_alpha + state.step * 2.0)
		return

	if needs_reset:
		trans = state.transform
		trans.origin = Vector3(initial_position.x, 0.0, initial_position.z)
		state.transform = trans
		state.linear_velocity = Vector3.ZERO
		needs_reset = false
		initial_position = base_initial_position
		return

	if needs_penalty_reset:
		trans = state.transform
		trans.origin = Vector3(0.0, 0.0, Globals.PENALTY_BOX_Z + 0.5)
		state.transform = trans
		state.linear_velocity = Vector3.ZERO
		needs_penalty_reset = false
		return

	if anim_state == "in_penalty":
		state.linear_velocity = Vector3.ZERO
		return

	# Contact checks (goalie bounce, heavy collisions, boards)
	for i in range(state.get_contact_count()):
		var collider = state.get_contact_collider_object(i)
		if collider == null:
			continue
		if collider is Goalie:
			var bounce_dir: Vector3 = global_position - collider.global_position
			bounce_dir.y = 0.0
			bounce_dir = bounce_dir.normalized() if bounce_dir.length_squared() > 0.001 else Vector3.RIGHT
			state.linear_velocity = bounce_dir * 7.5
			Globals.play_sound_at("Bump", global_position)
			continue
		if collider is Puck:
			continue
		if collider is StaticBody3D and collider.name == "IceFloor":
			continue

		var contact_vel: Vector3 = state.get_contact_local_velocity_at_position(i)
		var impact_speed: float = Vector2(contact_vel.x, contact_vel.z).length()
		if impact_speed > 8.5:
			rammed = true
			if collider is Skater and collider.statbook:
				var target_downed_before: bool = knocked_over > Globals.ticks
				take_damage(collider.statbook.check_damage * randf_range(0.6, 1.0) * 0.45)
				Globals.play_sound_at("Bump", global_position)
				var cname: String = collider.get_player_name()
				if not Globals.hit_stats.has(cname):
					Globals.hit_stats[cname] = 0
				Globals.hit_stats[cname] += 1
				Globals.record_skater_stat(collider.get_team_index(), collider.home_team, collider.jersey_number, collider.skater_name, "hits", 1)
				if not target_downed_before and knocked_over > Globals.ticks:
					if not Globals.down_stats.has(cname):
						Globals.down_stats[cname] = 0
					Globals.down_stats[cname] += 1
					Globals.record_skater_stat(collider.get_team_index(), collider.home_team, collider.jersey_number, collider.skater_name, "downs", 1)
			elif collider is StaticBody3D:
				take_damage(8.0)
				Globals.play_sound_at("Board", global_position)
