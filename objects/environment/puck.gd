class_name Puck
extends RigidBody3D

const PUCK_RADIUS: float = 0.17
const PUCK_HEIGHT: float = 0.065
const MAX_PUCK_SPEED: float = 34.0

# Compatibility placeholder: always null in pure manual 3D physics mode!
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
	posessor = null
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

	if _col_node:
		var should_disable: bool = freeze or not colidable
		if _col_node.disabled != should_disable:
			_col_node.disabled = should_disable

	var is_replay: bool = Globals.manager != null and Globals.manager.is_replay

	if not is_replay and not freeze:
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

	# Clamp maximum physical speed so physics stays stable
	var spd: float = state.linear_velocity.length()
	if spd > MAX_PUCK_SPEED:
		state.linear_velocity = state.linear_velocity * (MAX_PUCK_SPEED / spd)

	# Extra gentle sliding friction when flat on the ice
	if state.transform.origin.y < 0.12 and absf(state.linear_velocity.y) < 0.25:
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
