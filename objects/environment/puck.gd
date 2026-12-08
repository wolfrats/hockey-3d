class_name Puck
extends RigidBody3D

const PUCK_RADIUS: float = 0.17
const PUCK_HEIGHT: float = 0.065
const MAX_PUCK_SPEED: float = 34.0

# Active possessor when controlled by an Auto-Stick player (null in pure manual 3D physics mode)
var posessor = null
var colidable: bool = true
var initial_position: Vector3 = Vector3(0.0, 0.05, 0.0)
var reset_position: Vector3 = Vector3(0.0, 0.05, 0.0)
var needs_reset: bool = false

var last_touch_skater: Skater = null
var last_touch_time: float = -10.0
var last_possessor: String = ""
var assist_possessor: String = ""
var last_possessor_info: Dictionary = {}
var assist_possessor_info: Dictionary = {}
var possessor_team: bool = false
var shot_on_goal_counted: bool = false
var replay_possessed: bool = false

var trail: PuckTrail3D = null
var shadow_disc: MeshInstance3D = null
var ring_mesh: MeshInstance3D = null
var ring_color: Color = Color(0.18, 0.22, 0.28)
var _board_sound_cd: float = 0.0
var _stick_hit_cooldowns: Dictionary = {} # skater_id -> float
var _auto_control_cooldowns: Dictionary = {} # skater_id -> float
var _auto_carry_target: Vector3 = Vector3.ZERO
var _has_auto_carry_target: bool = false
var _posessor_exception_body: PhysicsBody3D = null
var intended_pass_receiver: Skater = null
var intended_pass_ghost = null
var intended_pass_timer: float = 0.0
var _col_node: CollisionShape3D = null
var _pending_stick_sep: Vector2 = Vector2.ZERO
var _has_pending_stick_vel: bool = false
var _pending_stick_vel: Vector3 = Vector3.ZERO
var _has_pending_stick_ang_vel: bool = false
var _pending_stick_ang_vel: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("pucks")
	initial_position = Vector3(global_position.x, maxf(0.05, global_position.y), global_position.z)
	reset_position = initial_position

	collision_layer = 2
	collision_mask = 15 # Ice/Boards/Posts(1) | Pucks(2) | Skaters(4) | Goalies(8) — Stick contact is handled by Stick3D sweep
	mass = 0.17
	gravity_scale = 1.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.20
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.85

	var phys := PhysicsMaterial.new()
	phys.friction = 0.04
	phys.bounce = 0.52
	physics_material_override = phys

	_col_node = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _col_node == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cyl := CylinderShape3D.new()
		cyl.radius = PUCK_RADIUS
		cyl.height = PUCK_HEIGHT
		col.shape = cyl
		add_child(col)
		_col_node = col

	_build_visuals()


func _build_visuals() -> void:
	if get_node_or_null("PuckMesh") == null:
		var mesh_node := MeshInstance3D.new()
		mesh_node.name = "PuckMesh"
		var cyl := CylinderMesh.new()
		cyl.top_radius = PUCK_RADIUS
		cyl.bottom_radius = PUCK_RADIUS
		cyl.height = PUCK_HEIGHT
		cyl.radial_segments = 24
		mesh_node.mesh = cyl

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.05, 0.05, 0.07)
		mat.roughness = 0.35
		mat.metallic = 0.12
		mesh_node.material_override = mat
		add_child(mesh_node)

		# Subtle high-contrast top ring so the puck is crisp on white ice in 3rd person
		ring_mesh = MeshInstance3D.new()
		ring_mesh.name = "PuckRing"
		var tor := TorusMesh.new()
		tor.inner_radius = PUCK_RADIUS * 0.62
		tor.outer_radius = PUCK_RADIUS * 0.94
		tor.rings = 16
		tor.ring_segments = 8
		ring_mesh.mesh = tor
		ring_mesh.position = Vector3(0.0, PUCK_HEIGHT * 0.45, 0.0)
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = ring_color
		rmat.roughness = 0.4
		ring_mesh.material_override = rmat
		add_child(ring_mesh)

	# Ground shadow disc directly on the ice under the puck (crucial depth cue for aerial pucks!)
	shadow_disc = MeshInstance3D.new()
	shadow_disc.name = "GroundShadow"
	shadow_disc.top_level = true
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := CylinderMesh.new()
	disc.top_radius = PUCK_RADIUS * 1.15
	disc.bottom_radius = PUCK_RADIUS * 1.15
	disc.height = 0.006
	disc.radial_segments = 16
	shadow_disc.mesh = disc
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.02, 0.06, 0.12, 0.35)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_disc.material_override = smat
	add_child(shadow_disc)

	# 3D Puck Trail
	trail = PuckTrail3D.new()
	trail.name = "Trail"
	add_child(trail)


func set_ring_color(col: Color) -> void:
	ring_color = col
	if ring_mesh != null and ring_mesh.material_override is StandardMaterial3D:
		(ring_mesh.material_override as StandardMaterial3D).albedo_color = col


func home(target_pos: Vector3 = Vector3(INF, INF, INF)) -> void:
	if is_finite(target_pos.x) and is_finite(target_pos.y) and is_finite(target_pos.z):
		reset_position = target_pos
	else:
		reset_position = initial_position
	needs_reset = true
	release_posessor(0.0)
	_auto_control_cooldowns.clear()
	intended_pass_receiver = null
	intended_pass_ghost = null
	intended_pass_timer = 0.0
	last_touch_skater = null
	last_touch_time = -10.0
	freeze = false
	global_position = reset_position
	rotation = Vector3.ZERO
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	shot_on_goal_counted = false
	last_possessor = ""
	assist_possessor = ""
	last_possessor_info = {}
	assist_possessor_info = {}
	_stick_hit_cooldowns.clear()
	_pending_stick_sep = Vector2.ZERO
	_has_pending_stick_vel = false
	_has_pending_stick_ang_vel = false
	if trail:
		trail.clear()


func apply_stick_contact(sep_xz: Vector2, new_vel: Vector3, set_ang_vel: bool = false, new_ang_vel: Vector3 = Vector3.ZERO) -> void:
	sleeping = false
	_pending_stick_sep += sep_xz
	_has_pending_stick_vel = true
	_pending_stick_vel = new_vel
	linear_velocity = new_vel
	if set_ang_vel:
		_has_pending_stick_ang_vel = true
		_pending_stick_ang_vel = new_ang_vel
		angular_velocity = new_ang_vel


func can_be_swept_by_skater(skater_id: int) -> bool:
	return not _stick_hit_cooldowns.has(skater_id)


func mark_swept_by_skater(skater_id: int, cd: float = 0.055) -> void:
	_stick_hit_cooldowns[skater_id] = cd


func can_auto_control_by_skater(skater_id: int) -> bool:
	return not _auto_control_cooldowns.has(skater_id)


func set_auto_control_cooldown(skater_id: int, duration: float) -> void:
	if duration <= 0.0:
		return
	_auto_control_cooldowns[skater_id] = maxf(float(_auto_control_cooldowns.get(skater_id, 0.0)), duration)


func assign_auto_posessor(skater: Skater) -> void:
	if skater == null or not is_instance_valid(skater):
		return
	if posessor == skater:
		return
	if skater.puck != null and is_instance_valid(skater.puck) and skater.puck != self:
		skater.puck.release_posessor(0.0)
	release_posessor(0.0)
	posessor = skater
	skater.puck = self
	intended_pass_receiver = null
	intended_pass_ghost = null
	intended_pass_timer = 0.0
	if skater is PhysicsBody3D:
		add_collision_exception_with(skater)
		_posessor_exception_body = skater
	sleeping = false
	register_touch(skater, 0.0)


func release_posessor(cooldown_for_prev: float = 0.0) -> void:
	if posessor != null:
		if is_instance_valid(posessor):
			if "puck" in posessor and posessor.puck == self:
				posessor.puck = null
			if cooldown_for_prev > 0.0:
				set_auto_control_cooldown(posessor.get_instance_id(), cooldown_for_prev)
	if _posessor_exception_body != null and is_instance_valid(_posessor_exception_body):
		remove_collision_exception_with(_posessor_exception_body)
	_posessor_exception_body = null
	posessor = null
	_has_auto_carry_target = false


func set_auto_carry_target(world_pos: Vector3) -> void:
	_auto_carry_target = world_pos
	_has_auto_carry_target = true


func set_intended_pass(receiver: Skater, passer: Skater) -> void:
	intended_pass_receiver = receiver
	intended_pass_ghost = passer.ghost if (passer != null and is_instance_valid(passer)) else null
	intended_pass_timer = 1.6 if receiver != null else 0.0


func launch_auto_shot(shooter: Skater, velocity: Vector3, is_pass: bool = false) -> void:
	if shooter == null or not is_instance_valid(shooter):
		return
	var sid: int = shooter.get_instance_id()
	release_posessor(0.30)
	mark_swept_by_skater(sid, 0.22)
	var spin_y: float = randf_range(-4.5, 4.5) if not is_pass else 0.0
	apply_stick_contact(Vector2.ZERO, velocity, true, Vector3(0.0, spin_y, 0.0))
	shot_on_goal_counted = false
	register_touch(shooter, velocity.length() if not is_pass else 0.0)


func _build_skater_info(skater: Skater) -> Dictionary:
	var current_name: String = "Home AI" if skater.home_team else "Away AI"
	var p_index: int = -1
	var p_color: Color = Color(0, 0, 0, 0)
	if skater.ghost:
		current_name = skater.ghost.name
		var raw_idx = skater.ghost.get("player_index")
		if raw_idx is int and raw_idx >= 0 and raw_idx < Globals.player_colors.size():
			p_index = raw_idx
			p_color = Globals.player_colors[p_index]
		else:
			p_color = Globals.get_player_color_from_label(current_name)
	return {
		"team_index": skater.get_team_index(),
		"home_team": skater.home_team,
		"number": skater.jersey_number,
		"name": skater.skater_name,
		"player_label": current_name,
		"player_index": p_index,
		"player_color": p_color,
	}


func register_touch(skater: Skater, impact_speed: float = 0.0) -> void:
	if skater == null or not is_instance_valid(skater):
		return
	var is_replay: bool = Globals.manager != null and Globals.manager.is_replay
	if is_replay:
		return

	last_touch_skater = skater
	last_touch_time = float(Globals.ticks) / 60.0
	if intended_pass_receiver != null and skater != intended_pass_receiver:
		intended_pass_receiver = null
		intended_pass_ghost = null
		intended_pass_timer = 0.0
	var current_info: Dictionary = _build_skater_info(skater)
	var current_name: String = str(current_info["player_label"])

	var same_team: bool = (skater.home_team == possessor_team) and not last_possessor_info.is_empty()
	var same_skater: bool = same_team and int(last_possessor_info.get("number", -1)) == skater.jersey_number
	if last_possessor_info.is_empty() or not same_skater:
		if same_team and not same_skater:
			assist_possessor = last_possessor
			assist_possessor_info = last_possessor_info.duplicate()
		elif not same_team:
			assist_possessor = ""
			assist_possessor_info = {}

	last_possessor = current_name
	last_possessor_info = current_info
	possessor_team = skater.home_team

	if impact_speed > 5.0:
		shot_on_goal_counted = false
		if Globals.manager != null and Globals.manager.has_signal("shot"):
			Globals.manager.shot.emit(skater.home_team, global_position, linear_velocity)

	# Trigger delayed penalty enforcement when offending team physically touches the puck!
	if Globals.manager != null and Globals.manager.has_method("on_puck_possessed"):
		Globals.manager.on_puck_possessed(skater)

	# Faceoff completion: first real physical stick hit after puck drop starts live play!
	if Globals.manager != null and not Globals.manager.is_practice and Globals.manager.anim_manager != null:
		if Globals.manager.anim_manager.current_phase == AnimationManager.Phase.FACE_OFF and not freeze:
			var cname: String = skater.get_player_name()
			if not Globals.faceoff_won_stats.has(cname):
				Globals.faceoff_won_stats[cname] = 0
			Globals.faceoff_won_stats[cname] += 1
			Globals.manager.anim_manager.set_phase(AnimationManager.Phase.PLAYING)

	# Auto-swap for Auto-Stick players when an AI teammate touches the puck in live play
	if skater.ghost == null and posessor == null and not skater.is_out_of_play() and skater.anim_state == "":
		_try_auto_swap_to_teammate(skater)


func _try_auto_swap_to_teammate(target_skater: Skater, preferred_player = null) -> bool:
	if Globals.manager == null or target_skater == null or not is_instance_valid(target_skater):
		return false
	if target_skater.ghost != null or target_skater.is_out_of_play():
		return false
	if Globals.manager.anim_manager != null:
		var ph: int = Globals.manager.anim_manager.current_phase
		if ph != AnimationManager.Phase.PLAYING:
			return false
	var chosen_player = null
	var min_dist: float = INF
	for p in Globals.manager.get_active_players():
		if p.player_index < 0 or p.skater == null or not is_instance_valid(p.skater):
			continue
		if not p.has_method("is_auto_stick_enabled") or not p.is_auto_stick_enabled():
			continue
		if p.player_index < Globals.player_auto_swap.size() and not Globals.player_auto_swap[p.player_index]:
			continue
		if p.skater.home_team != target_skater.home_team:
			continue
		if p.skater is Skater and p.skater.puck != null:
			continue
		if preferred_player != null and p == preferred_player:
			chosen_player = p
			break
		var d: float = p.skater.global_position.distance_squared_to(target_skater.global_position)
		if d < min_dist:
			min_dist = d
			chosen_player = p
	if chosen_player != null:
		var old_skater = chosen_player.skater
		if old_skater != null and is_instance_valid(old_skater):
			if old_skater.has_method("release_grab"):
				old_skater.release_grab()
			if "sprinting" in old_skater:
				old_skater.sprinting = false
			if "charging" in old_skater:
				old_skater.charging = false
			old_skater.ghost = null
		if "power" in chosen_player:
			chosen_player.power = 0.0
		if "auto_swing_timer" in chosen_player:
			chosen_player.auto_swing_timer = 0.0
		if chosen_player.has_method("_hide_aim_arrow"):
			chosen_player._hide_aim_arrow()
		target_skater.ghost = chosen_player
		chosen_player.skater = target_skater
		return true
	return false


func _physics_process(delta: float) -> void:
	if _board_sound_cd > 0.0:
		_board_sound_cd = maxf(0.0, _board_sound_cd - delta)

	var expired: Array = []
	for sid in _stick_hit_cooldowns:
		_stick_hit_cooldowns[sid] = float(_stick_hit_cooldowns[sid]) - delta
		if float(_stick_hit_cooldowns[sid]) <= 0.0:
			expired.append(sid)
	for sid in expired:
		_stick_hit_cooldowns.erase(sid)

	var expired_auto: Array = []
	for sid in _auto_control_cooldowns:
		_auto_control_cooldowns[sid] = float(_auto_control_cooldowns[sid]) - delta
		if float(_auto_control_cooldowns[sid]) <= 0.0:
			expired_auto.append(sid)
	for sid in expired_auto:
		_auto_control_cooldowns.erase(sid)

	if intended_pass_timer > 0.0:
		intended_pass_timer = maxf(0.0, intended_pass_timer - delta)
		if intended_pass_timer <= 0.0:
			intended_pass_receiver = null
			intended_pass_ghost = null

	if posessor != null:
		var still_valid: bool = is_instance_valid(posessor) and not freeze and visible and colidable \
			and not posessor.is_out_of_play() and posessor.anim_state == "" \
			and posessor.knocked_over <= Globals.ticks and posessor.ghost != null
		if not still_valid:
			release_posessor(0.0)

	if _col_node:
		var should_disable: bool = freeze or not colidable
		if _col_node.disabled != should_disable:
			_col_node.disabled = should_disable

	var is_replay: bool = Globals.manager != null and Globals.manager.is_replay

	if not is_replay and not freeze:
		# Smooth Auto-Stick pass reception & Auto-Swap when pass reaches intended teammate
		if posessor == null and intended_pass_receiver != null and is_instance_valid(intended_pass_receiver) and visible and colidable:
			var rcv: Skater = intended_pass_receiver
			if not rcv.is_out_of_play() and rcv.anim_state == "" and rcv.knocked_over <= Globals.ticks and global_position.y <= 0.48:
				var d_xz: float = Vector2(global_position.x - rcv.global_position.x, global_position.z - rcv.global_position.z).length()
				if d_xz <= 1.75 and can_auto_control_by_skater(rcv.get_instance_id()):
					var swapped: bool = false
					if rcv.ghost == null:
						swapped = _try_auto_swap_to_teammate(rcv, intended_pass_ghost)
					if rcv.ghost != null and rcv.ghost.has_method("is_auto_stick_enabled") and rcv.ghost.is_auto_stick_enabled() and rcv.puck == null:
						assign_auto_posessor(rcv)
						if linear_velocity.length() > 3.0:
							Globals.play_sound_at("HitSlow", global_position, true)
					elif swapped:
						intended_pass_receiver = null
						intended_pass_ghost = null
						intended_pass_timer = 0.0
		# Out of arena safety net
		if absf(global_position.x) > Globals.RINK_HALF_LENGTH + 3.5 \
				or absf(global_position.z) > Globals.RINK_HALF_WIDTH + 3.5 \
				or global_position.y < -1.5 or global_position.y > 14.0:
			home()

		# Keep puck upright on the ice surface (prevents weird endless rolling on its rim)
		if global_position.y < 0.25:
			var up: Vector3 = global_transform.basis.y
			var tilt_axis: Vector3 = up.cross(Vector3.UP)
			if tilt_axis.length_squared() > 0.0001:
				apply_torque(tilt_axis * 0.28)

		# Check direct physical contacts with skaters (skate/shin blocks)
		for body in get_colliding_bodies():
			if body is Skater and not body.is_out_of_play():
				if posessor != null and body == posessor:
					continue
				register_touch(body, linear_velocity.length() * 0.5)

	# Update ground shadow disc
	if shadow_disc:
		shadow_disc.visible = visible
		if visible:
			var h: float = maxf(0.0, global_position.y - PUCK_HEIGHT * 0.5)
			shadow_disc.global_position = Vector3(global_position.x, 0.008, global_position.z)
			var s: float = clampf(1.0 + h * 0.22, 1.0, 1.9)
			shadow_disc.scale = Vector3(s, 1.0, s)

	# Update 3D trail
	if trail:
		trail.step_trail(delta, global_position, linear_velocity, visible and not needs_reset)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if needs_reset:
		var t := Transform3D(Basis.IDENTITY, reset_position)
		state.set_transform(t)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		needs_reset = false
		_pending_stick_sep = Vector2.ZERO
		_has_pending_stick_vel = false
		_has_pending_stick_ang_vel = false
		if trail:
			trail.clear()
		return

	if _pending_stick_sep.length_squared() > 0.000001:
		var sep: Vector2 = _pending_stick_sep
		var sep_len: float = sep.length()
		if sep_len > 0.25:
			sep = sep * (0.25 / sep_len)
		var t_sep: Transform3D = state.transform
		t_sep.origin.x = clampf(t_sep.origin.x + sep.x, -Globals.RINK_HALF_LENGTH + PUCK_RADIUS, Globals.RINK_HALF_LENGTH - PUCK_RADIUS)
		t_sep.origin.z = clampf(t_sep.origin.z + sep.y, -Globals.RINK_HALF_WIDTH + PUCK_RADIUS, Globals.RINK_HALF_WIDTH - PUCK_RADIUS)
		state.transform = t_sep
		_pending_stick_sep = Vector2.ZERO

	if _has_pending_stick_vel:
		state.linear_velocity = _pending_stick_vel
		_has_pending_stick_vel = false

	if _has_pending_stick_ang_vel:
		state.angular_velocity = _pending_stick_ang_vel
		_has_pending_stick_ang_vel = false

	# Automated stickhandling carry steering when held by an Auto-Stick player
	if posessor != null and is_instance_valid(posessor) and _has_auto_carry_target:
		var p_pos: Vector3 = state.transform.origin
		var sk_pos: Vector3 = posessor.global_position
		var dist_from_skater: float = Vector2(p_pos.x - sk_pos.x, p_pos.z - sk_pos.z).length()
		if dist_from_skater > 2.65:
			call_deferred("release_posessor", 0.30)
		else:
			var sk_vel: Vector3 = posessor.linear_velocity
			var err_xz := Vector2(_auto_carry_target.x - p_pos.x, _auto_carry_target.z - p_pos.z)
			var corr_xz: Vector2 = err_xz * 26.0
			var corr_len: float = corr_xz.length()
			if corr_len > 14.0:
				corr_xz = corr_xz * (14.0 / corr_len)
			var target_y: float = PUCK_HEIGHT * 0.5 + 0.008
			var vy: float = clampf((target_y - p_pos.y) * 18.0, -4.0, 4.0)
			state.linear_velocity = Vector3(sk_vel.x + corr_xz.x, vy, sk_vel.z + corr_xz.y)
			if state.transform.basis.y.y < 0.98:
				var t_flat: Transform3D = state.transform
				t_flat.basis = Basis.IDENTITY
				state.transform = t_flat
			state.angular_velocity = Vector3(0.0, state.angular_velocity.y * 0.85, 0.0)

	# Clamp maximum physical speed so physics stays stable
	var spd: float = state.linear_velocity.length()
	if spd > MAX_PUCK_SPEED:
		state.linear_velocity = state.linear_velocity * (MAX_PUCK_SPEED / spd)

	# Extra gentle sliding friction when flat on the ice (skipped while carried on stick)
	if posessor == null and state.transform.origin.y < 0.12 and absf(state.linear_velocity.y) < 0.25:
		var horiz := Vector2(state.linear_velocity.x, state.linear_velocity.z)
		var hspd: float = horiz.length()
		if hspd > 0.001:
			var next_spd: float = maxf(0.0, hspd - 0.55 * state.step)
			horiz = horiz * (next_spd / hspd)
			state.linear_velocity.x = horiz.x
			state.linear_velocity.z = horiz.y

	# Audio feedback on board / post impacts
	if _board_sound_cd <= 0.0:
		for i in range(state.get_contact_count()):
			var collider = state.get_contact_collider_object(i)
			if collider is StaticBody3D and collider.name != "IceFloor":
				var nrm: Vector3 = state.get_contact_local_normal(i)
				var impact: float = absf(state.linear_velocity.dot(nrm))
				if impact > 3.5:
					_board_sound_cd = 0.08
					if collider.name == "PostsBody":
						Globals.play_sound_at("HitFast", global_position, true)
					else:
						Globals.play_sound_at("Board", global_position, true)
					break
