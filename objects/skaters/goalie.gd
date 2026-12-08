class_name Goalie
extends RigidBody3D

@export var ghost: Ghost
@export var home_team: bool = true
@export var stats: Stats.ClassTypes = Stats.ClassTypes.HEAVY
@export var jersey_number: int = 30
@export var skater_name: String = ""
@export var max_z: float = 1.45
@export var min_z: float = -1.45

var statbook: Stats.StatBlock = null
var rammed: bool = false
var charging: bool = false
var knocked_over: int = 0
var home_x: float = -22.2
var anim_state: String = ""
var needs_reset: bool = false
var pulled: bool = false
var extra_attacker: Skater = null

var block_timer: float = 0.0
var bump_timer: float = 0.0
var visual_root: Node3D = null
var body_pivot: Node3D = null
var left_pad_pivot: Node3D = null
var right_pad_pivot: Node3D = null
var puck = null


func _ready() -> void:
	home_x = global_position.x
	global_position.y = 0.0
	statbook = StatBook.Classes[stats]

	collision_layer = 8
	collision_mask = 15 # Ice/Boards(1) | Pucks(2) | Skaters(4) | Goalies(8)
	mass = 120.0
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	contact_monitor = true
	max_contacts_reported = 8
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 4.0

	var phys := PhysicsMaterial.new()
	phys.friction = 0.2
	phys.bounce = 0.55
	physics_material_override = phys

	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		# Wide goalie butterfly/pads stance!
		box.size = Vector3(0.68, 1.42, 1.18)
		col.shape = box
		col.position = Vector3(0.0, 0.71, 0.0)
		add_child(col)

	var team_index: int = get_team_index()
	var profile: Dictionary = Globals.get_goalie_profile(team_index)
	jersey_number = clampi(int(profile.get("number", 30)), 1, 98)
	skater_name = str(profile.get("name", "Goalie #%d" % jersey_number))

	_build_goalie_visual(team_index, profile)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, cast_shadows: bool = true) -> MeshInstance3D:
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


func _build_goalie_visual(team_index: int, profile: Dictionary) -> void:
	visual_root = Node3D.new()
	visual_root.name = "GoalieVisual"
	# Face center ice: home goalie faces +X (+90 deg Y), away goalie faces -X (-90 deg Y)
	visual_root.rotation.y = PI * 0.5 if home_team else -PI * 0.5
	add_child(visual_root)

	body_pivot = Node3D.new()
	body_pivot.name = "GoalieBodyPivot"
	visual_root.add_child(body_pivot)

	var colors: Dictionary = Globals.get_team_colors(team_index, home_team)
	var skin_col: Color = Color.from_string(str(profile.get("skin", "")), Globals.skin_tone)
	var nose_col: Color = Color.from_string(str(profile.get("nose", "")), Globals.derive_nose_color(skin_col))
	var eye_col: Color = Color.from_string(str(profile.get("eye", "")), Globals.eye_color)

	var jersey_mat := StandardMaterial3D.new()
	jersey_mat.albedo_color = colors["jersey"]
	jersey_mat.roughness = 0.80

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = colors.get("pants", Color(0.38, 1.0, 0.97))
	pad_mat.roughness = 0.78

	var white_trim_mat := StandardMaterial3D.new()
	white_trim_mat.albedo_color = Color(0.95, 0.96, 0.98)
	white_trim_mat.roughness = 0.65

	var helmet_mat := StandardMaterial3D.new()
	helmet_mat.albedo_color = colors["helmet"]
	helmet_mat.roughness = 0.42
	helmet_mat.metallic = 0.08

	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = skin_col
	face_mat.roughness = 0.75

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = eye_col
	eye_mat.roughness = 0.35

	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = nose_col
	nose_mat.roughness = 0.75

	var cage_mat := StandardMaterial3D.new()
	cage_mat.albedo_color = Color(0.97, 0.98, 1.0)
	cage_mat.roughness = 0.35

	var skate_mat := StandardMaterial3D.new()
	skate_mat.albedo_color = Color(0.56, 0.58, 0.62)
	skate_mat.roughness = 0.55

	var gstick_paddle_mat := StandardMaterial3D.new()
	gstick_paddle_mat.albedo_color = Color(0.72, 0.74, 0.78)
	gstick_paddle_mat.roughness = 0.52

	var gstick_shaft_mat := StandardMaterial3D.new()
	gstick_shaft_mat.albedo_color = Color(0.14, 0.16, 0.20)
	gstick_shaft_mat.roughness = 0.45

	var gstick_blade_mat := StandardMaterial3D.new()
	gstick_blade_mat.albedo_color = Color(0.09, 0.10, 0.13)
	gstick_blade_mat.roughness = 0.86

	# --- WIDE CHIBI GOALIE LEG PADS & SKATES (animated into splits on saves!) ---
	left_pad_pivot = Node3D.new()
	left_pad_pivot.position = Vector3(-0.27, 0.44, 0.04)
	body_pivot.add_child(left_pad_pivot)
	_add_box(left_pad_pivot, Vector3(0.32, 0.36, 0.28), Vector3(0.0, -0.18, 0.02), pad_mat, Vector3.ZERO, true)
	_add_box(left_pad_pivot, Vector3(0.10, 0.34, 0.30), Vector3(-0.07, -0.18, 0.02), white_trim_mat, Vector3.ZERO, false)
	_add_box(left_pad_pivot, Vector3(0.24, 0.10, 0.34), Vector3(0.0, -0.37, 0.04), skate_mat, Vector3.ZERO, true)

	right_pad_pivot = Node3D.new()
	right_pad_pivot.position = Vector3(0.27, 0.44, 0.04)
	body_pivot.add_child(right_pad_pivot)
	_add_box(right_pad_pivot, Vector3(0.32, 0.36, 0.28), Vector3(0.0, -0.18, 0.02), pad_mat, Vector3.ZERO, true)
	_add_box(right_pad_pivot, Vector3(0.10, 0.34, 0.30), Vector3(0.07, -0.18, 0.02), white_trim_mat, Vector3.ZERO, false)
	_add_box(right_pad_pivot, Vector3(0.24, 0.10, 0.34), Vector3(0.0, -0.37, 0.04), skate_mat, Vector3.ZERO, true)

	# --- BULKY CHIBI GOALIE TORSO ---
	_add_box(body_pivot, Vector3(0.74, 0.48, 0.44), Vector3(0.0, 0.68, 0.0), jersey_mat, Vector3.ZERO, true)

	# Front pixel-sharp team logo
	var logo_tex: Texture2D = Globals.get_team_logo_texture(team_index)
	if logo_tex != null:
		var lq := MeshInstance3D.new()
		var lm := QuadMesh.new()
		lm.size = Vector2(0.34, 0.34)
		lq.mesh = lm
		lq.position = Vector3(0.0, 0.69, 0.226)
		lq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lmat := StandardMaterial3D.new()
		lmat.albedo_texture = logo_tex
		lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lmat.roughness = 0.75
		lq.material_override = lmat
		body_pivot.add_child(lq)

	# Back pixel-sharp jersey number
	var num_tex: ImageTexture = Globals.get_number_texture(jersey_number)
	if num_tex:
		var nq := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.36, 0.36)
		nq.mesh = qm
		nq.position = Vector3(0.0, 0.70, -0.226)
		nq.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		nq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var nmat := StandardMaterial3D.new()
		nmat.albedo_texture = num_tex
		nmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		nmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		nmat.roughness = 0.75
		nq.material_override = nmat
		body_pivot.add_child(nq)

	# --- OVERSIZED CHIBI GOALIE HEAD + STEPPED HELMET + CHIN GUARD + WHITE CAGE ---
	var head := Node3D.new()
	head.name = "GoalieHead"
	head.position = Vector3(0.0, 1.26, 0.02)
	body_pivot.add_child(head)

	_add_box(head, Vector3(0.56, 0.46, 0.50), Vector3(0.0, -0.02, 0.02), face_mat, Vector3.ZERO, true)
	_add_box(head, Vector3(0.10, 0.10, 0.04), Vector3(-0.13, 0.05, 0.272), eye_mat, Vector3.ZERO, false)
	_add_box(head, Vector3(0.10, 0.10, 0.04), Vector3(0.13, 0.05, 0.272), eye_mat, Vector3.ZERO, false)
	_add_box(head, Vector3(0.10, 0.09, 0.06), Vector3(0.0, -0.06, 0.285), nose_mat, Vector3.ZERO, false)

	# Stepped retro voxel goalie helmet + projecting chin guard
	_add_box(head, Vector3(0.72, 0.24, 0.64), Vector3(0.0, 0.24, -0.02), helmet_mat, Vector3.ZERO, true)
	_add_box(head, Vector3(0.56, 0.11, 0.50), Vector3(0.0, 0.40, -0.03), helmet_mat, Vector3.ZERO, false)
	_add_box(head, Vector3(0.72, 0.48, 0.34), Vector3(0.0, -0.02, -0.17), helmet_mat, Vector3.ZERO, true)
	_add_box(head, Vector3(0.62, 0.12, 0.36), Vector3(0.0, -0.27, 0.14), helmet_mat, Vector3.ZERO, false)

	# Crisp white goalie mask cage bars across the face
	for cy in [0.09, -0.09]:
		_add_box(head, Vector3(0.56, 0.034, 0.035), Vector3(0.0, cy, 0.315), cage_mat, Vector3.ZERO, false)
	for cx in [-0.17, 0.17]:
		_add_box(head, Vector3(0.034, 0.34, 0.035), Vector3(cx, -0.01, 0.315), cage_mat, Vector3.ZERO, false)

	# --- CHUNKY CATCHER GLOVE (left) & BLOCKER + HAND (right) ---
	_add_box(body_pivot, Vector3(0.28, 0.32, 0.24), Vector3(-0.52, 0.74, 0.24), pad_mat, Vector3.ZERO, true)
	_add_box(body_pivot, Vector3(0.26, 0.32, 0.16), Vector3(0.50, 0.68, 0.24), pad_mat, Vector3.ZERO, true)
	_add_box(body_pivot, Vector3(0.16, 0.16, 0.16), Vector3(0.42, 0.62, 0.32), face_mat, Vector3.ZERO, false)

	# --- SCULPTED 3D GOALIE STICK (wide paddle, taped blade, upper shaft & knob!) ---
	var gstick := Node3D.new()
	gstick.name = "GoalieStick3D"
	body_pivot.add_child(gstick)

	# Blade pivot so blade & white stripe never inherit non-uniform MeshInstance scale
	var gblade_pivot := Node3D.new()
	gblade_pivot.position = Vector3(0.06, 0.095, 0.34)
	gblade_pivot.rotation_degrees = Vector3(0.0, -6.0, 0.0)
	gstick.add_child(gblade_pivot)
	_add_box(gblade_pivot, Vector3(0.72, 0.15, 0.042), Vector3.ZERO, gstick_blade_mat, Vector3.ZERO, true)
	_add_box(gblade_pivot, Vector3(0.14, 0.154, 0.046), Vector3(-0.18, 0.0, 0.0), white_trim_mat, Vector3.ZERO, false)

	# Collinear tilted paddle -> upper shaft -> top knob rising cleanly through the blocker hand
	var paddle_root := Node3D.new()
	paddle_root.position = Vector3(0.39, 0.18, 0.32)
	paddle_root.rotation_degrees = Vector3(0.0, 0.0, -8.0)
	gstick.add_child(paddle_root)
	_add_box(paddle_root, Vector3(0.13, 0.52, 0.044), Vector3(0.0, 0.26, 0.0), gstick_paddle_mat, Vector3.ZERO, true)
	_add_box(paddle_root, Vector3(0.136, 0.16, 0.048), Vector3(0.0, 0.25, 0.0), helmet_mat, Vector3.ZERO, false)
	_add_box(paddle_root, Vector3(0.048, 0.56, 0.036), Vector3(0.0, 0.77, 0.0), gstick_shaft_mat, Vector3.ZERO, true)
	_add_box(paddle_root, Vector3(0.072, 0.06, 0.056), Vector3(0.0, 1.06, 0.0), white_trim_mat, Vector3.ZERO, false)


func home() -> void:
	needs_reset = true


func get_team_index() -> int:
	return Globals.home_team_index if home_team else Globals.away_team_index


func pull() -> void:
	if pulled:
		return
	pulled = true
	var skater_scene = load("res://objects/skaters/skater.tscn")
	extra_attacker = skater_scene.instantiate()
	extra_attacker.home_team = home_team
	extra_attacker.global_position = Vector3(Globals.HOME_BENCH_X if home_team else Globals.AWAY_BENCH_X, 0.0, Globals.BENCH_Z + 2.0)
	extra_attacker.stats = Stats.ClassTypes.MEDIUM
	var manager = get_parent()
	var team_node = manager.get_node_or_null("Team1" if home_team else "Team2")
	if team_node:
		team_node.call_deferred("add_child", extra_attacker)

	if ghost:
		var temp_ghost = ghost
		ghost.skater = null
		ghost = null
		temp_ghost.skater = extra_attacker
		extra_attacker.ghost = temp_ghost

	visible = false
	set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
	set_deferred("freeze", true)


func return_to_net() -> void:
	if not pulled:
		return
	pulled = false
	visible = true
	set_deferred("process_mode", Node.PROCESS_MODE_INHERIT)
	set_deferred("freeze", false)
	needs_reset = true

	if extra_attacker != null and is_instance_valid(extra_attacker):
		if extra_attacker.ghost:
			var temp_ghost = extra_attacker.ghost
			extra_attacker.ghost.skater = null
			extra_attacker.ghost = null
			temp_ghost.skater = self
			ghost = temp_ghost
		extra_attacker.remove_from_group("skaters")
		extra_attacker.queue_free()
		extra_attacker = null


func _process(delta: float) -> void:
	if visual_root == null:
		return
	var blend: float = clampf(delta * 16.0, 0.0, 1.0)
	if block_timer > 0.0:
		block_timer = maxf(0.0, block_timer - delta)
		# Classic 2D-sprite butterfly splits drop when blocking a shot!
		visual_root.scale = visual_root.scale.lerp(Vector3(1.12, 0.90, 1.04), blend)
		if body_pivot:
			body_pivot.position.y = lerpf(body_pivot.position.y, -0.18, blend)
		if left_pad_pivot:
			left_pad_pivot.rotation.z = lerpf(left_pad_pivot.rotation.z, -1.05, blend)
		if right_pad_pivot:
			right_pad_pivot.rotation.z = lerpf(right_pad_pivot.rotation.z, 1.05, blend)
	elif bump_timer > 0.0:
		bump_timer = maxf(0.0, bump_timer - delta)
		visual_root.scale = visual_root.scale.lerp(Vector3(1.06, 1.06, 1.06), clampf(delta * 12.0, 0.0, 1.0))
		if body_pivot:
			body_pivot.position.y = lerpf(body_pivot.position.y, 0.0, blend)
		if left_pad_pivot:
			left_pad_pivot.rotation.z = lerpf(left_pad_pivot.rotation.z, 0.0, blend)
		if right_pad_pivot:
			right_pad_pivot.rotation.z = lerpf(right_pad_pivot.rotation.z, 0.0, blend)
	else:
		var rec: float = clampf(delta * 10.0, 0.0, 1.0)
		visual_root.scale = visual_root.scale.lerp(Vector3.ONE, rec)
		if body_pivot:
			body_pivot.position.y = lerpf(body_pivot.position.y, 0.0, rec)
		if left_pad_pivot:
			left_pad_pivot.rotation.z = lerpf(left_pad_pivot.rotation.z, 0.0, rec)
		if right_pad_pivot:
			right_pad_pivot.rotation.z = lerpf(right_pad_pivot.rotation.z, 0.0, rec)


func _select_threat_puck() -> Puck:
	var pucks := get_tree().get_nodes_in_group("pucks")
	var best: Puck = null
	var best_score: float = INF
	var toward_sign: float = -1.0 if home_team else 1.0
	for node in pucks:
		if not (node is Puck):
			continue
		var p: Puck = node as Puck
		if not p.visible:
			continue
		var dist: float = global_position.distance_to(p.global_position)
		var approach_speed: float = maxf(0.0, p.linear_velocity.x * toward_sign)
		var score: float = dist - approach_speed * 0.65
		if score < best_score:
			best_score = score
			best = p
	return best


func _physics_process(delta: float) -> void:
	if Globals.manager != null and Globals.manager.is_replay:
		return
	if ghost:
		ghost.handle(delta, self)
		return

	var puck_node: Puck = _select_threat_puck()
	if puck_node == null:
		return

	var difficulty: int = Globals.home_ai_difficulty if home_team else Globals.away_ai_difficulty
	var target_z: float = clampf(puck_node.global_position.z, min_z, max_z)
	var out_sign: float = 1.0 if home_team else -1.0
	var target_x: float = home_x

	# Challenge slightly out of crease when puck is in the slot
	var puck_in_zone: bool = (puck_node.global_position.x < -8.0) if home_team else (puck_node.global_position.x > 8.0)
	if puck_in_zone:
		var challenge: float = 0.45 if difficulty == 0 else (0.75 if difficulty == 1 else 1.05)
		target_x = home_x + out_sign * challenge

	# Predict puck intercept Z when a shot is flying toward the net!
	var pvel: Vector3 = puck_node.linear_velocity
	var moving_toward_net: bool = (pvel.x < -3.0) if home_team else (pvel.x > 3.0)
	if moving_toward_net and absf(pvel.x) > 0.5:
		var t_arrive: float = (home_x - puck_node.global_position.x) / pvel.x
		if t_arrive > 0.0 and t_arrive < 1.2:
			var pred_z: float = puck_node.global_position.z + pvel.z * t_arrive
			var react_blend: float = 0.45 if difficulty == 0 else (0.72 if difficulty == 1 else 0.92)
			target_z = clampf(lerpf(target_z, pred_z, react_blend), min_z, max_z)

	var speed_gain: float = 24.0 if difficulty == 0 else (34.0 if difficulty == 1 else 44.0)
	var err_x: float = target_x - global_position.x
	var err_z: float = target_z - global_position.z
	apply_central_force(Vector3(clampf(err_x, -1.5, 1.5), 0.0, clampf(err_z, -1.5, 1.5)) * mass * speed_gain)


func impulse(dx: float, dz: float) -> void:
	apply_central_force(Vector3(dx, 0.0, dz) * mass * 26.0)


func do_check() -> void:
	pass


func do_grab(_is_just_pressed: bool = true) -> void:
	pass


func release_grab() -> void:
	pass


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var trans: Transform3D = state.transform
	if absf(trans.origin.y) > 0.001:
		trans.origin.y = 0.0
		state.transform = trans
	state.linear_velocity.y = 0.0
	state.angular_velocity = Vector3.ZERO

	if needs_reset:
		trans = state.transform
		trans.origin = Vector3(home_x, 0.0, 0.0)
		state.transform = trans
		state.linear_velocity = Vector3.ZERO
		needs_reset = false
		return

	for i in range(state.get_contact_count()):
		var collider = state.get_contact_collider_object(i)
		if collider is Puck:
			var p: Puck = collider as Puck
			if p.posessor != null:
				p.call_deferred("release_posessor", 0.40)
			block_timer = 0.45
			# Kick rebound outward & slightly toward corners like real goalie pads!
			var out_x: float = 1.0 if home_team else -1.0
			var side_z: float = signf(p.global_position.z - global_position.z)
			if absf(side_z) < 0.1:
				side_z = -1.0 if randf() < 0.5 else 1.0
			var kick_dir := Vector3(out_x * 0.85, 0.12, side_z * 0.55).normalized()
			var kick_spd: float = clampf(p.linear_velocity.length() * 0.55 + 4.0, 4.5, 12.5)
			p.linear_velocity = kick_dir * kick_spd
			Globals.play_sound_at("Bump", global_position, true)

			if not p.shot_on_goal_counted and p.last_possessor != "":
				if not Globals.shot_stats.has(p.last_possessor):
					Globals.shot_stats[p.last_possessor] = 0
				Globals.shot_stats[p.last_possessor] += 1
				if not p.last_possessor_info.is_empty():
					var info: Dictionary = p.last_possessor_info
					Globals.record_skater_stat(
						int(info.get("team_index", -1)),
						bool(info.get("home_team", false)),
						int(info.get("number", 0)),
						str(info.get("name", "")),
						"shots",
						1
					)
				var is_live_play: bool = Globals.manager == null or (not Globals.manager.is_practice and (Globals.manager.anim_manager == null or Globals.manager.anim_manager.current_phase == AnimationManager.Phase.PLAYING))
				if is_live_play and p.possessor_team != home_team:
					Globals.record_skater_stat(get_team_index(), home_team, jersey_number, skater_name, "saves", 1)
				p.shot_on_goal_counted = true

			if Globals.manager != null and Globals.manager.has_method("on_shootout_goalie_touch"):
				Globals.manager.on_shootout_goalie_touch(self)
		elif collider is Skater:
			bump_timer = 0.35
