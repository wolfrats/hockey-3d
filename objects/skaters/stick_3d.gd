class_name Stick3D
extends Node3D

# Physical stick constants (meters / rad/s)
const MIN_REACH: float = 0.82
const MAX_REACH: float = 1.88
const DEFAULT_REACH: float = 1.28
const BLADE_LENGTH: float = 0.60
const BLADE_HEIGHT: float = 0.22
const BLADE_THICKNESS: float = 0.09
const BLADE_CENTER_Y: float = 0.11
const BLADE_LIFT_HEIGHT: float = 0.30
const SHAFT_LENGTH: float = 1.48

const MAX_ANG_SPEED: float = 17.5
const MAX_RADIAL_SPEED: float = 9.0
const MOMENTUM_TRANSFER_SCALE: float = 0.35
const SUBSTEPS: int = 5

var owner_skater = null # Skater
var team_accent_color: Color = Color(0.20, 0.65, 1.0)

# Control targets (world-space XZ angle = atan2(z, x), reach in meters, loft 0..1, lift 0..1)
var target_angle: float = 0.0
var target_reach: float = DEFAULT_REACH
var target_loft: float = 0.0
var target_lift: float = 0.0

# Current simulated stick state
var current_angle: float = 0.0
var current_reach: float = DEFAULT_REACH
var current_loft: float = 0.0
var current_lift: float = 0.0
var angular_velocity: float = 0.0
var radial_velocity: float = 0.0

var prev_blade_center: Vector3 = Vector3.ZERO
var prev_heel: Vector3 = Vector3.ZERO
var prev_toe: Vector3 = Vector3.ZERO
var has_prev_pose: bool = false

# World-space grip points for skater hand animation
var top_hand_world: Vector3 = Vector3.ZERO
var bottom_hand_world: Vector3 = Vector3.ZERO

# Visual pivot nodes
var blade_body: Node3D = null
var blade_visual: Node3D = null
var shaft_pivot: Node3D = null
var shaft_stripe_mat: StandardMaterial3D = null
var aim_reticle: MeshInstance3D = null
var aim_reticle_mat: StandardMaterial3D = null
var stick_visible: bool = true
var suppress_aim_reticle: bool = false

var _sound_cd: float = 0.0


static func _make_part_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, cast_shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Globals.get_unit_box_mesh()
	mi.scale = size
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build_blade_visuals(parent: Node3D) -> void:
	# Sleek curved hockey blade sharing the global unit BoxMesh (4 boxes, 3 materials)
	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.13, 0.14, 0.17)
	carbon_mat.roughness = 0.45
	carbon_mat.metallic = 0.12

	var tape_mat := StandardMaterial3D.new()
	tape_mat.albedo_color = Color(0.08, 0.09, 0.11)
	tape_mat.roughness = 0.88

	var white_tape_mat := StandardMaterial3D.new()
	white_tape_mat.albedo_color = Color(0.92, 0.93, 0.96)
	white_tape_mat.roughness = 0.82

	# Carbon heel
	_make_part_box(parent, Vector3(0.15, 0.142, 0.036), Vector3(-0.195, -0.020, 0.0), carbon_mat, Vector3.ZERO, true)
	# Curved taped mid-blade
	_make_part_box(parent, Vector3(0.28, 0.128, 0.028), Vector3(0.015, -0.028, 0.014), tape_mat, Vector3(0.0, -7.0, 0.0), true)
	# Crisp white athletic tape accent stripe near the toe
	_make_part_box(parent, Vector3(0.095, 0.132, 0.031), Vector3(0.145, -0.028, 0.034), white_tape_mat, Vector3(0.0, -11.5, 0.0), false)
	# Tapered curved toe tip with subtle upward rocker
	_make_part_box(parent, Vector3(0.125, 0.100, 0.022), Vector3(0.235, -0.022, 0.056), tape_mat, Vector3(0.0, -16.0, 6.0), false)


static func build_shaft_visuals(parent: Node3D, accent_color: Color) -> StandardMaterial3D:
	# Sleek constant-length composite shaft sharing the global unit BoxMesh (4 boxes, 3 materials)
	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color(0.10, 0.11, 0.14)
	carbon_mat.roughness = 0.42
	carbon_mat.metallic = 0.15

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = accent_color
	stripe_mat.roughness = 0.38
	stripe_mat.metallic = 0.10

	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color(0.92, 0.93, 0.96)
	grip_mat.roughness = 0.86

	# Full rectangular composite shaft from blade heel up to butt-end (y = 0.0..1.46)
	_make_part_box(parent, Vector3(0.046, 1.46, 0.034), Vector3(0.0, 0.73, 0.0), carbon_mat, Vector3.ZERO, true)
	# Pro team-colored graphic accent band along mid-shaft
	_make_part_box(parent, Vector3(0.050, 0.30, 0.038), Vector3(0.0, 0.72, 0.0), stripe_mat, Vector3.ZERO, false)
	# Upper white athletic grip tape wrap (y = 1.26..1.45)
	_make_part_box(parent, Vector3(0.054, 0.20, 0.042), Vector3(0.0, 1.35, 0.0), grip_mat, Vector3.ZERO, false)
	# Flared white athletic tape butt-end knob
	_make_part_box(parent, Vector3(0.070, 0.060, 0.058), Vector3(0.0, SHAFT_LENGTH - 0.01, 0.0), grip_mat, Vector3.ZERO, false)

	return stripe_mat


func _ready() -> void:
	top_level = true
	_build_stick_nodes()


func set_team_accent(col: Color) -> void:
	team_accent_color = col
	if shaft_stripe_mat != null:
		shaft_stripe_mat.albedo_color = col


func _build_stick_nodes() -> void:
	# 3D blade pivot node (physics contact with Puck is resolved continuously via sub-stepped 3D sweep below,
	# so no separate physics collider is attached to avoid Jolt fighting the swept resolver)
	blade_body = Node3D.new()
	blade_body.name = "BladeBody"

	blade_visual = Node3D.new()
	blade_visual.name = "BladeVisual"
	build_blade_visuals(blade_visual)
	blade_body.add_child(blade_visual)

	add_child(blade_body)

	# Constant-length sculpted hockey shaft anchored cleanly at the blade heel
	shaft_pivot = Node3D.new()
	shaft_pivot.name = "StickShaftPivot"
	shaft_stripe_mat = build_shaft_visuals(shaft_pivot, team_accent_color)
	add_child(shaft_pivot)

	# Subtle ice-surface reticle for human-controlled skaters
	aim_reticle = MeshInstance3D.new()
	aim_reticle.name = "StickReticle"
	aim_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := TorusMesh.new()
	ring.inner_radius = 0.16
	ring.outer_radius = 0.22
	ring.rings = 18
	ring.ring_segments = 8
	aim_reticle.mesh = ring
	aim_reticle_mat = StandardMaterial3D.new()
	aim_reticle_mat.albedo_color = Color(0.25, 0.90, 1.0, 0.55)
	aim_reticle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_reticle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_reticle.material_override = aim_reticle_mat
	aim_reticle.visible = false
	add_child(aim_reticle)


func snap_to_angle(world_angle: float, reach: float = DEFAULT_REACH) -> void:
	target_angle = world_angle
	current_angle = world_angle
	target_reach = clampf(reach, MIN_REACH, MAX_REACH)
	current_reach = target_reach
	target_lift = 0.0
	current_lift = 0.0
	angular_velocity = 0.0
	radial_velocity = 0.0
	has_prev_pose = false
	_update_visual_and_body(true)


func set_stick_active(active: bool) -> void:
	if stick_visible == active and visible == active:
		return
	stick_visible = active
	visible = active


func get_blade_world_position() -> Vector3:
	if owner_skater == null or not is_instance_valid(owner_skater):
		return global_position
	var origin: Vector3 = owner_skater.global_position
	var radial := Vector3(cos(current_angle), 0.0, sin(current_angle))
	var blade_y: float = BLADE_CENTER_Y + current_lift * BLADE_LIFT_HEIGHT
	return Vector3(origin.x, 0.0, origin.z) + radial * current_reach + Vector3(0.0, blade_y, 0.0)


func step_physics(delta: float, is_human: bool, can_collide: bool) -> void:
	if owner_skater == null or not is_instance_valid(owner_skater):
		return
	if _sound_cd > 0.0:
		_sound_cd = maxf(0.0, _sound_cd - delta)

	if not stick_visible:
		if aim_reticle:
			aim_reticle.visible = false
		has_prev_pose = false
		return

	var shot_mult: float = 1.0
	if owner_skater.statbook != null:
		shot_mult = clampf(owner_skater.statbook.shot_power, 0.85, 1.35)

	# Smooth spring-damper angular and radial stick motion (fast & punchy, never teleports!)
	var max_ang: float = MAX_ANG_SPEED * (1.0 + current_loft * 0.18) * sqrt(shot_mult)
	var angle_err: float = wrapf(target_angle - current_angle, -PI, PI)
	var desired_ang_vel: float = clampf(angle_err * 18.0, -max_ang, max_ang)
	angular_velocity = lerpf(angular_velocity, desired_ang_vel, clampf(delta * 24.0, 0.0, 1.0))
	current_angle = wrapf(current_angle + angular_velocity * delta, -PI, PI)

	var clamped_reach: float = clampf(target_reach, MIN_REACH, MAX_REACH)
	var reach_err: float = clamped_reach - current_reach
	var desired_rad_vel: float = clampf(reach_err * 18.0, -MAX_RADIAL_SPEED, MAX_RADIAL_SPEED)
	radial_velocity = lerpf(radial_velocity, desired_rad_vel, clampf(delta * 22.0, 0.0, 1.0))
	current_reach = clampf(current_reach + radial_velocity * delta, MIN_REACH, MAX_REACH)

	current_loft = lerpf(current_loft, clampf(target_loft, 0.0, 1.0), clampf(delta * 16.0, 0.0, 1.0))
	current_lift = lerpf(current_lift, clampf(target_lift, 0.0, 1.0), clampf(delta * 26.0, 0.0, 1.0))

	_update_visual_and_body(false)

	# Show target reticle for human player (hidden in Auto-Stick mode)
	if aim_reticle:
		aim_reticle.visible = is_human and can_collide and not suppress_aim_reticle
		if aim_reticle.visible:
			var o: Vector3 = owner_skater.global_position
			var tr := Vector3(cos(target_angle), 0.0, sin(target_angle)) * clamped_reach
			aim_reticle.global_position = Vector3(o.x + tr.x, 0.02 + current_lift * BLADE_LIFT_HEIGHT, o.z + tr.z)
			if aim_reticle_mat:
				var base_c: Color = Color(0.25, 0.90, 1.0, 0.55)
				var loft_c: Color = Color(1.0, 0.72, 0.15, 0.85)
				var lift_c: Color = Color(0.85, 0.96, 1.0, 0.45)
				var col: Color = base_c.lerp(loft_c, current_loft)
				aim_reticle_mat.albedo_color = col.lerp(lift_c, current_lift * 0.65)
				var s: float = 1.0 + current_loft * 0.35
				aim_reticle.scale = Vector3(s, 1.0, s)

	# Swept 3D physics stick-blade <-> puck contact resolution!
	var o_pos: Vector3 = owner_skater.global_position
	var radial := Vector3(cos(current_angle), 0.0, sin(current_angle))
	var blade_y: float = BLADE_CENTER_Y + current_lift * BLADE_LIFT_HEIGHT
	var curr_center := Vector3(o_pos.x, 0.0, o_pos.z) + radial * current_reach + Vector3(0.0, blade_y, 0.0)
	var curr_heel: Vector3 = curr_center - radial * (BLADE_LENGTH * 0.45)
	var curr_toe: Vector3 = curr_center + radial * (BLADE_LENGTH * 0.55)

	if can_collide and has_prev_pose:
		_resolve_swept_puck_contacts(delta, curr_heel, curr_toe, radial, shot_mult)

	prev_blade_center = curr_center
	prev_heel = curr_heel
	prev_toe = curr_toe
	has_prev_pose = true


func _update_visual_and_body(_teleport: bool) -> void:
	if owner_skater == null or not is_instance_valid(owner_skater) or not is_inside_tree():
		return
	var o_pos: Vector3 = owner_skater.global_position
	var radial := Vector3(cos(current_angle), 0.0, sin(current_angle))
	var tangent := Vector3(-sin(current_angle), 0.0, cos(current_angle))
	var blade_y: float = BLADE_CENTER_Y + current_lift * BLADE_LIFT_HEIGHT
	var blade_pos := Vector3(o_pos.x, 0.0, o_pos.z) + radial * current_reach + Vector3(0.0, blade_y, 0.0)

	# Blade local X = radial (heel->toe), local Y = up (tilted by loft), local Z = tangent (blade face normal)
	var blade_basis := Basis(radial, Vector3.UP, tangent).orthonormalized()
	var swing_sign: float = -1.0 if angular_velocity < -0.5 else 1.0
	var loft_rad: float = current_loft * deg_to_rad(32.0) * swing_sign
	blade_basis = blade_basis.rotated(radial, loft_rad)

	var blade_xform := Transform3D(blade_basis, blade_pos)
	if blade_body and blade_body.is_inside_tree():
		blade_body.global_transform = blade_xform

	# Constant-length sculpted hockey shaft seamlessly joined at the blade heel!
	if shaft_pivot and shaft_pivot.is_inside_tree():
		var heel_joint_world: Vector3 = blade_xform * Vector3(-0.24, 0.025, 0.0)
		var reach_frac: float = clampf((current_reach - MIN_REACH) / maxf(MAX_REACH - MIN_REACH, 0.001), 0.0, 1.0)
		var guide_radial: float = lerpf(0.24, 0.52, reach_frac)
		var guide_y: float = lerpf(0.84, 0.72, reach_frac) + current_lift * 0.24
		var upper_guide: Vector3 = Vector3(o_pos.x, guide_y, o_pos.z) + radial * guide_radial - tangent * 0.14
		var shaft_vec: Vector3 = upper_guide - heel_joint_world
		var dist_to_guide: float = maxf(0.30, shaft_vec.length())
		var y_ax: Vector3 = shaft_vec / dist_to_guide

		var z_proj: Vector3 = tangent - y_ax * tangent.dot(y_ax)
		var z_ax: Vector3 = z_proj.normalized() if z_proj.length_squared() > 0.0001 else (Vector3.BACK if absf(y_ax.z) < 0.92 else Vector3.RIGHT)
		var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
		z_ax = x_ax.cross(y_ax).normalized()

		shaft_pivot.global_transform = Transform3D(Basis(x_ax, y_ax, z_ax).orthonormalized(), heel_joint_world)

		var top_dist: float = clampf(dist_to_guide, 0.80, SHAFT_LENGTH - 0.08)
		var bot_dist: float = clampf(top_dist - 0.34, 0.38, top_dist - 0.20)
		top_hand_world = heel_joint_world + y_ax * top_dist
		bottom_hand_world = heel_joint_world + y_ax * bot_dist


func _resolve_swept_puck_contacts(delta: float, curr_heel: Vector3, curr_toe: Vector3, radial: Vector3, shot_mult: float) -> void:
	var pucks := get_tree().get_nodes_in_group("pucks")
	if pucks.is_empty():
		return

	var skater_id: int = owner_skater.get_instance_id()
	var skater_vel: Vector3 = owner_skater.linear_velocity
	var skater_xz := Vector3(owner_skater.global_position.x, 0.0, owner_skater.global_position.z)
	var hit_radius: float = Puck.PUCK_RADIUS + BLADE_THICKNESS * 0.55

	var blade_y: float = curr_heel.y
	var blade_bottom_y: float = blade_y - BLADE_HEIGHT * 0.5
	var blade_top_y: float = blade_y + BLADE_HEIGHT * 0.5
	var puck_half_h: float = Puck.PUCK_HEIGHT * 0.5

	for node in pucks:
		if not (node is Puck):
			continue
		var puck: Puck = node as Puck
		if puck.freeze or not puck.colidable or not puck.visible:
			continue

		var p_pos: Vector3 = puck.global_position
		var rough_dist_sq: float = Vector2(p_pos.x - skater_xz.x, p_pos.z - skater_xz.z).length_squared()
		if rough_dist_sq > 9.5:
			continue

		var puck_bottom_y: float = p_pos.y - puck_half_h
		var puck_top_y: float = p_pos.y + puck_half_h
		if puck_top_y < blade_bottom_y or puck_bottom_y > blade_top_y + 0.12:
			continue

		if not puck.can_be_swept_by_skater(skater_id):
			continue

		if puck.posessor != null:
			if puck.posessor == owner_skater:
				continue
			if is_instance_valid(puck.posessor) and puck.posessor.home_team == owner_skater.home_team:
				continue

		var hit_found: bool = false
		var hit_closest: Vector3 = Vector3.ZERO
		var hit_dist: float = INF
		var hit_t: float = 1.0

		for s in range(1, SUBSTEPS + 1):
			var t: float = float(s) / float(SUBSTEPS)
			var h_t: Vector3 = prev_heel.lerp(curr_heel, t)
			var toe_t: Vector3 = prev_toe.lerp(curr_toe, t)
			var c_pt: Vector3 = _closest_point_on_segment_xz(p_pos, h_t, toe_t)
			var d_xz: float = Vector2(p_pos.x - c_pt.x, p_pos.z - c_pt.z).length()
			if d_xz <= hit_radius:
				hit_found = true
				hit_closest = c_pt
				hit_dist = d_xz
				hit_t = t
				break

		if not hit_found:
			continue

		# Opposing stick poke/sweep dislodges an Auto-Stick puck carrier cleanly!
		if puck.posessor != null and is_instance_valid(puck.posessor) and puck.posessor.home_team != owner_skater.home_team:
			puck.release_posessor(0.45)
		elif puck.posessor == null and owner_skater.ghost != null and owner_skater.ghost.has_method("try_acquire_puck_from_stick"):
			if owner_skater.ghost.try_acquire_puck_from_stick(owner_skater, puck):
				continue

		var r_vec: Vector3 = Vector3(hit_closest.x - skater_xz.x, 0.0, hit_closest.z - skater_xz.z)
		var r_len: float = maxf(0.2, r_vec.length())
		var r_dir: Vector3 = r_vec / r_len
		var tan_dir := Vector3(-r_dir.z, 0.0, r_dir.x)
		var blade_sweep_vel: Vector3 = tan_dir * (angular_velocity * r_len) + r_dir * radial_velocity
		var blade_world_vel: Vector3 = Vector3(skater_vel.x, 0.0, skater_vel.z) + blade_sweep_vel

		var puck_vel_xz := Vector3(puck.linear_velocity.x, 0.0, puck.linear_velocity.z)
		var rel_vel: Vector3 = blade_world_vel - puck_vel_xz
		var swing_speed: float = blade_sweep_vel.length()
		var rel_speed: float = rel_vel.length()

		var push_vec := Vector3(p_pos.x - hit_closest.x, 0.0, p_pos.z - hit_closest.z)
		var push_n: Vector3 = push_vec.normalized() if push_vec.length_squared() > 0.0001 else (rel_vel.normalized() if rel_speed > 0.1 else tan_dir)

		var pen: float = hit_radius - hit_dist
		var sep_xz := Vector2.ZERO
		if pen > 0.002:
			sep_xz = Vector2(push_n.x, push_n.z) * (pen + 0.004)

		if swing_speed < 4.8:
			var cushion_blend: float = clampf(delta * 26.0, 0.0, 0.85)
			if rel_speed > 5.0:
				cushion_blend = 0.72
			var soft_blade_vel: Vector3 = Vector3(skater_vel.x, 0.0, skater_vel.z) + blade_sweep_vel * MOMENTUM_TRANSFER_SCALE
			var target_vel: Vector3 = soft_blade_vel + push_n * maxf(0.0, pen * 4.0)
			var blended_xz: Vector3 = puck_vel_xz.lerp(target_vel, cushion_blend)
			puck.apply_stick_contact(sep_xz, Vector3(blended_xz.x, puck.linear_velocity.y * 0.45, blended_xz.z))
			puck.register_touch(owner_skater, rel_speed * 0.4)
			if rel_speed > 2.5 and _sound_cd <= 0.0:
				_sound_cd = 0.12
				Globals.play_sound_at("HitSlow", p_pos, true)
		else:
			var sweep_dir: Vector3 = blade_sweep_vel / maxf(swing_speed, 0.001)
			var hit_dir: Vector3 = sweep_dir
			if rel_speed > 0.5 and rel_vel.dot(sweep_dir) > 0.0:
				hit_dir = (sweep_dir * 0.72 + (rel_vel / rel_speed) * 0.28).normalized()

			var closing_speed: float = maxf(0.0, (blade_world_vel - puck_vel_xz).dot(hit_dir))
			var effective_speed: float = maxf(swing_speed * 1.15, closing_speed)
			var flex_boost: float = 1.05 + clampf((swing_speed - 3.5) / 14.0, 0.0, 0.42)
			var out_speed: float = clampf(effective_speed * flex_boost * shot_mult * MOMENTUM_TRANSFER_SCALE, 2.2, 16.0)
			var new_vel_xz: Vector3 = hit_dir * out_speed + Vector3(skater_vel.x, 0.0, skater_vel.z) * 0.28

			var vy: float = puck.linear_velocity.y
			if current_loft > 0.06 and out_speed > 3.0:
				var loft_rad: float = lerpf(deg_to_rad(8.0), deg_to_rad(28.0), current_loft)
				vy = clampf(out_speed * sin(loft_rad) * 0.72, 0.8, 6.2)
			elif out_speed > 9.5:
				vy = maxf(vy, clampf((out_speed - 9.0) * 0.16, 0.3, 1.5))

			puck.apply_stick_contact(sep_xz, Vector3(new_vel_xz.x, vy, new_vel_xz.z), true, Vector3(0.0, angular_velocity * 0.8, 0.0))
			puck.mark_swept_by_skater(skater_id, 0.075)
			puck.register_touch(owner_skater, out_speed)

			if _sound_cd <= 0.0:
				_sound_cd = 0.08
				if out_speed >= 11.0:
					Globals.play_sound_at("HitFast", p_pos, true)
					_spawn_ice_spray(p_pos, hit_dir, 14, 4.2)
					if owner_skater.ghost != null and Globals.manager != null and Globals.manager.has_method("add_camera_shake"):
						Globals.manager.add_camera_shake(0.15)
				elif out_speed >= 6.5:
					Globals.play_sound_at("HitMedium", p_pos, true)
					_spawn_ice_spray(p_pos, hit_dir, 8, 2.8)
				else:
					Globals.play_sound_at("HitSlow", p_pos, true)


func _spawn_ice_spray(origin: Vector3, dir: Vector3, count: int, spd: float) -> void:
	if Globals.manager != null:
		Globals.manager.spawn_ice_spray(origin + Vector3(0.0, 0.06, 0.0), dir, count, spd)


func _closest_point_on_segment_xz(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len_sq: float = ab.length_squared()
	if len_sq < 0.00001:
		return a
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t: float = clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return Vector3(a.x + ab.x * t, a.y, a.z + ab.y * t)
