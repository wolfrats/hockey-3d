extends Ghost

@export var device_id: int = -2
var skater = null
var puck: Puck = null
var player_index: int = -1
var player_color: Color = Color.RED

var prev_button_state: Dictionary = {}
var cur_button_state: Dictionary = {}

# Current manual stick aim state
var stick_world_angle: float = 0.0
var stick_reach: float = Stick3D.DEFAULT_REACH
var stick_loft: float = 0.0
var stick_lift: float = 0.0
var _stick_initialized: bool = false

# Auto-Stick control mode state (matches ../hockey aiming & charging)
var power: float = 0.0
var shot_dir: Vector3 = Vector3.RIGHT
var auto_dribble_phase: float = 0.0
var auto_swing_timer: float = 0.0
var auto_swing_follow_angle: float = 0.0
var auto_swing_loft: float = 0.0
var auto_faceoff_swing_timer: float = 0.0
var auto_faceoff_cooldown: float = 0.0

# 3D on-ice player ring, stamina bar & Auto-Stick aiming arrow
var ring_mesh: MeshInstance3D = null
var ring_mat: StandardMaterial3D = null
var stamina_bar_bg: MeshInstance3D = null
var stamina_bar_fill: MeshInstance3D = null
var stamina_fill_mat: StandardMaterial3D = null
var aim_arrow_root: Node3D = null
var aim_shaft_bg: MeshInstance3D = null
var aim_shaft_fill: MeshInstance3D = null
var aim_head_bg: MeshInstance3D = null
var aim_head_fill: MeshInstance3D = null
var aim_arrow_mat: StandardMaterial3D = null


func _ready() -> void:
	_build_indicator_3d()
	_build_aim_arrow_3d()


func get_auto_stick_mode() -> int:
	return Globals.get_player_auto_stick_mode(player_index, device_id)


func is_auto_stick_enabled() -> bool:
	return get_auto_stick_mode() != Globals.AutoStickMode.OFF


func is_auto_stick_active_for(cur_skater) -> bool:
	var mode: int = get_auto_stick_mode()
	if mode == Globals.AutoStickMode.ON_ALWAYS:
		return true
	if mode == Globals.AutoStickMode.ON_FOR_OFFENSE:
		if cur_skater is Skater:
			return cur_skater.puck != null and is_instance_valid(cur_skater.puck) and cur_skater.puck.posessor == cur_skater
	return false


func _build_indicator_3d() -> void:
	ring_mesh = MeshInstance3D.new()
	ring_mesh.name = "IndicatorRing"
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tor := TorusMesh.new()
	tor.inner_radius = 0.52
	tor.outer_radius = 0.64
	tor.rings = 24
	tor.ring_segments = 8
	ring_mesh.mesh = tor
	ring_mesh.position = Vector3(0.0, 0.02, 0.0)
	ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(player_color.r, player_color.g, player_color.b, 0.85)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mesh.material_override = ring_mat
	add_child(ring_mesh)

	# Small stamina bar floating subtly behind/below skater
	stamina_bar_bg = MeshInstance3D.new()
	stamina_bar_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bg_m := BoxMesh.new()
	bg_m.size = Vector3(0.9, 0.012, 0.10)
	stamina_bar_bg.mesh = bg_m
	stamina_bar_bg.position = Vector3(0.0, 0.022, 0.82)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.05, 0.05, 0.08, 0.65)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stamina_bar_bg.material_override = bg_mat
	add_child(stamina_bar_bg)

	stamina_bar_fill = MeshInstance3D.new()
	stamina_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fl_m := BoxMesh.new()
	fl_m.size = Vector3(0.86, 0.015, 0.07)
	stamina_bar_fill.mesh = fl_m
	stamina_bar_fill.position = Vector3(0.0, 0.025, 0.82)
	stamina_fill_mat = StandardMaterial3D.new()
	stamina_fill_mat.albedo_color = Color(0.25, 0.95, 0.35, 0.9)
	stamina_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stamina_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stamina_bar_fill.material_override = stamina_fill_mat
	add_child(stamina_bar_fill)


func _make_triangle_arrow_mesh(tip_x: float, back_x: float, half_w: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(tip_x, 0.0, 0.0),
		Vector3(back_x, 0.0, half_w),
		Vector3(back_x, 0.0, -half_w),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.UP,
		Vector3.UP,
		Vector3.UP,
	])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_aim_arrow_3d() -> void:
	aim_arrow_root = Node3D.new()
	aim_arrow_root.name = "AimArrow3D"
	aim_arrow_root.position = Vector3(0.0, 0.04, 0.0)
	aim_arrow_root.visible = false
	add_child(aim_arrow_root)

	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.04, 0.06, 0.10, 0.85)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	aim_arrow_mat = StandardMaterial3D.new()
	aim_arrow_mat.albedo_color = Color(0.20, 0.85, 0.25, 0.94)
	aim_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	aim_shaft_bg = MeshInstance3D.new()
	aim_shaft_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sbg_m := BoxMesh.new()
	sbg_m.size = Vector3(1.0, 0.008, 0.34)
	aim_shaft_bg.mesh = sbg_m
	aim_shaft_bg.material_override = bg_mat
	aim_arrow_root.add_child(aim_shaft_bg)

	aim_shaft_fill = MeshInstance3D.new()
	aim_shaft_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sfl_m := BoxMesh.new()
	sfl_m.size = Vector3(1.0, 0.012, 0.22)
	aim_shaft_fill.mesh = sfl_m
	aim_shaft_fill.material_override = aim_arrow_mat
	aim_arrow_root.add_child(aim_shaft_fill)

	aim_head_bg = MeshInstance3D.new()
	aim_head_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_head_bg.mesh = _make_triangle_arrow_mesh(0.70, -0.06, 0.44)
	aim_head_bg.material_override = bg_mat
	aim_arrow_root.add_child(aim_head_bg)

	aim_head_fill = MeshInstance3D.new()
	aim_head_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_head_fill.mesh = _make_triangle_arrow_mesh(0.58, 0.0, 0.34)
	aim_head_fill.material_override = aim_arrow_mat
	aim_arrow_root.add_child(aim_head_fill)


func _hide_aim_arrow() -> void:
	if aim_arrow_root != null:
		aim_arrow_root.visible = false


func _update_aim_arrow_3d(dir: Vector3, charge_power: float) -> void:
	if aim_arrow_root == null:
		return
	var dir_xz := Vector3(dir.x, 0.0, dir.z)
	if dir_xz.length_squared() < 0.0001:
		dir_xz = Vector3.RIGHT
	else:
		dir_xz = dir_xz.normalized()

	var p_clamped: float = clampf(charge_power, 0.0, 1.0)
	aim_arrow_root.visible = true
	aim_arrow_root.rotation.y = atan2(-dir_xz.z, dir_xz.x)

	var start_x: float = 0.70
	var shaft_len: float = 0.55 + p_clamped * 2.85
	aim_shaft_bg.scale = Vector3(shaft_len + 0.08, 1.0, 1.0)
	aim_shaft_bg.position = Vector3(start_x + shaft_len * 0.5 - 0.02, 0.002, 0.0)
	aim_shaft_fill.scale = Vector3(shaft_len, 1.0, 1.0)
	aim_shaft_fill.position = Vector3(start_x + shaft_len * 0.5, 0.010, 0.0)
	aim_head_bg.position = Vector3(start_x + shaft_len, 0.002, 0.0)
	aim_head_fill.position = Vector3(start_x + shaft_len, 0.012, 0.0)

	if aim_arrow_mat != null:
		if p_clamped < 0.33:
			aim_arrow_mat.albedo_color = Color(0.18, 0.86, 0.24, 0.94)
		elif p_clamped < 0.66:
			aim_arrow_mat.albedo_color = Color(0.96, 0.88, 0.16, 0.94)
		else:
			aim_arrow_mat.albedo_color = Color(0.95, 0.20, 0.18, 0.96)


func set_color(c: Color) -> void:
	player_color = c
	if ring_mat:
		ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)


func _update_buttons() -> void:
	if device_id == -1 or device_id == Globals.DEVICE_KEYBOARD_1:
		return
	if device_id == Globals.DEVICE_KEYBOARD_2:
		var kb: Dictionary = Globals.get_keyboard_bindings(device_id)
		for action in Globals.GAMEPAD_ACTIONS:
			if not prev_button_state.has(action):
				prev_button_state[action] = false
				cur_button_state[action] = false
			else:
				prev_button_state[action] = cur_button_state[action]
			var keycode: int = int(kb.get(action, 0))
			cur_button_state[action] = (keycode > 0 and Input.is_physical_key_pressed(keycode as Key))
		return
	if device_id >= 0:
		var jmap: Dictionary = Globals.get_joypad_bindings(device_id)
		for action in Globals.GAMEPAD_ACTIONS:
			if not prev_button_state.has(action):
				prev_button_state[action] = false
				cur_button_state[action] = false
			else:
				prev_button_state[action] = cur_button_state[action]
			cur_button_state[action] = Globals.is_joy_binding_pressed(device_id, jmap.get(action, {}))


func is_action_just_pressed_custom(action: String) -> bool:
	if device_id == Globals.DEVICE_KEYBOARD_1 and Input.is_action_just_pressed(action):
		return true
	if (device_id >= 0 or device_id == Globals.DEVICE_KEYBOARD_2) and cur_button_state.has(action):
		return cur_button_state[action] and not prev_button_state[action]
	return false


func is_action_pressed_custom(action: String) -> bool:
	if device_id == Globals.DEVICE_KEYBOARD_1 and Input.is_action_pressed(action):
		return true
	if (device_id >= 0 or device_id == Globals.DEVICE_KEYBOARD_2) and cur_button_state.has(action):
		return cur_button_state[action]
	return false


func is_action_just_released_custom(action: String) -> bool:
	if device_id == Globals.DEVICE_KEYBOARD_1 and Input.is_action_just_released(action):
		return true
	if (device_id >= 0 or device_id == Globals.DEVICE_KEYBOARD_2) and cur_button_state.has(action):
		return not cur_button_state[action] and prev_button_state[action]
	return false


func get_axis_custom(axis_name: String) -> float:
	var val: float = 0.0
	if device_id == Globals.DEVICE_KEYBOARD_1:
		if axis_name == "skate_x":
			val = Input.get_axis("skate_left", "skate_right")
		elif axis_name == "skate_y":
			val = Input.get_axis("skate_up", "skate_down")
	elif device_id == Globals.DEVICE_KEYBOARD_2:
		var kb: Dictionary = Globals.get_keyboard_bindings(device_id)
		var neg_act: String = "skate_left" if axis_name == "skate_x" else "skate_up"
		var pos_act: String = "skate_right" if axis_name == "skate_x" else "skate_down"
		var neg_code: int = int(kb.get(neg_act, 0))
		var pos_code: int = int(kb.get(pos_act, 0))
		var neg_down: float = 1.0 if (neg_code > 0 and Input.is_physical_key_pressed(neg_code as Key)) else 0.0
		var pos_down: float = 1.0 if (pos_code > 0 and Input.is_physical_key_pressed(pos_code as Key)) else 0.0
		val = pos_down - neg_down
	elif device_id >= 0:
		var joy_val: float = 0.0
		if axis_name == "skate_x":
			joy_val = Input.get_joy_axis(device_id, JOY_AXIS_LEFT_X)
		elif axis_name == "skate_y":
			joy_val = Input.get_joy_axis(device_id, JOY_AXIS_LEFT_Y)

		if absf(joy_val) > 0.18:
			val = joy_val
		else:
			var neg_btn: int = JOY_BUTTON_DPAD_LEFT if axis_name == "skate_x" else JOY_BUTTON_DPAD_UP
			var pos_btn: int = JOY_BUTTON_DPAD_RIGHT if axis_name == "skate_x" else JOY_BUTTON_DPAD_DOWN
			var neg_down: float = 1.0 if (not Globals.is_joy_dpad_bound(device_id, neg_btn) and Input.is_joy_button_pressed(device_id, neg_btn as JoyButton)) else 0.0
			var pos_down: float = 1.0 if (not Globals.is_joy_dpad_bound(device_id, pos_btn) and Input.is_joy_button_pressed(device_id, pos_btn as JoyButton)) else 0.0
			val = pos_down - neg_down
	return val


func _get_camera_basis_xz() -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return {"fwd": Vector3.RIGHT, "right": Vector3(0.0, 0.0, 1.0)}
	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.RIGHT
	else:
		fwd = fwd.normalized()
	var right: Vector3 = cam.global_transform.basis.x
	right.y = 0.0
	if right.length_squared() < 0.0001:
		right = Vector3(-fwd.z, 0.0, fwd.x)
	else:
		right = right.normalized()
	return {"fwd": fwd, "right": right}


func _update_stick_aim_from_input(cur_skater: Skater, cam_axes: Dictionary) -> void:
	if not _stick_initialized:
		stick_world_angle = 0.0 if cur_skater.home_team else PI
		stick_reach = Stick3D.DEFAULT_REACH
		_stick_initialized = true

	var cam_fwd: Vector3 = cam_axes["fwd"]
	var cam_right: Vector3 = cam_axes["right"]

	if device_id == Globals.DEVICE_KEYBOARD_1:
		# Mouse raycast onto the 3D ice plane (y = 0.08) directly sets stick angle & reach!
		# Freeze stick angle update while MMB-orbiting the camera so looking around doesn't flail the stick.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			var cam: Camera3D = get_viewport().get_camera_3d()
			if cam != null:
				var mouse_pos: Vector2 = get_viewport().get_mouse_position()
				var ray_origin: Vector3 = cam.project_ray_origin(mouse_pos)
				var ray_dir: Vector3 = cam.project_ray_normal(mouse_pos)
				if absf(ray_dir.y) > 0.001:
					var t: float = (0.08 - ray_origin.y) / ray_dir.y
					if t > 0.1 and t < 160.0:
						var aim_pt: Vector3 = ray_origin + ray_dir * t
						var to_aim := Vector3(aim_pt.x - cur_skater.global_position.x, 0.0, aim_pt.z - cur_skater.global_position.z)
						var dist: float = to_aim.length()
						if dist > 0.20:
							stick_world_angle = atan2(to_aim.z, to_aim.x)
							# Map mouse distance from skater smoothly into stick reach
							stick_reach = clampf(dist * 0.42 + 0.55, Stick3D.MIN_REACH, Stick3D.MAX_REACH)

		# Left Mouse Button lifts the stick blade higher than the puck
		stick_lift = 1.0 if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0.0

		# Right Mouse Button or Space/shoot key opens the blade face for lofted shots & saucer passes
		var want_loft: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or is_action_pressed_custom("shoot")
		stick_loft = 1.0 if want_loft else 0.0

	elif device_id >= 0:
		# Gamepad Right Stick directly controls 3D stick angle & extension!
		var rx: float = Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_X)
		var ry: float = Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_Y)
		var r_vec2 := Vector2(rx, ry)
		var r_len: float = r_vec2.length()
		if r_len > 0.14:
			var world_stick: Vector3 = cam_right * rx + cam_fwd * (-ry)
			if world_stick.length_squared() > 0.001:
				stick_world_angle = atan2(world_stick.z, world_stick.x)
				stick_reach = lerpf(Stick3D.MIN_REACH, Stick3D.MAX_REACH, clampf((r_len - 0.14) / 0.86, 0.0, 1.0))
		else:
			stick_reach = lerpf(stick_reach, Stick3D.DEFAULT_REACH, 0.15)

		# Analog Left Trigger lifts the stick blade higher than the puck
		stick_lift = clampf(Input.get_joy_axis(device_id, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0)

		# Analog Right Trigger or shoot button opens the blade face for lifted shots / saucer passes
		var rt: float = clampf(Input.get_joy_axis(device_id, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
		var loft_btn: float = 1.0 if is_action_pressed_custom("shoot") else 0.0
		stick_loft = maxf(rt, loft_btn)

	elif device_id == Globals.DEVICE_KEYBOARD_2:
		# Keyboard 2 fallback: stick aims in skating direction, shoot/pass keys sweep stick!
		stick_lift = 0.0
		var f: Vector3 = cur_skater.facing_dir
		if f.length_squared() > 0.01:
			var base_ang: float = atan2(f.z, f.x)
			if is_action_pressed_custom("shoot"):
				stick_world_angle = wrapf(base_ang - 0.85, -PI, PI)
				stick_reach = Stick3D.MAX_REACH
				stick_loft = 0.85
			else:
				stick_world_angle = wrapf(base_ang + 0.35, -PI, PI)
				stick_reach = Stick3D.DEFAULT_REACH
				stick_loft = 0.0

	cur_skater.set_stick_control(stick_world_angle, stick_reach, stick_loft, stick_lift)


func handle_faceoff_stick(delta: float, cur_skater: Skater, puck_node: Puck) -> void:
	self.skater = cur_skater
	_hide_aim_arrow()
	power = 0.0
	auto_swing_timer = 0.0
	cur_skater.charging = false
	if get_auto_stick_mode() == Globals.AutoStickMode.ON_ALWAYS:
		if cur_skater.stick:
			cur_skater.stick.suppress_aim_reticle = true
		var to_p: Vector3 = puck_node.global_position - cur_skater.global_position
		to_p.y = 0.0
		var p_ang: float = atan2(to_p.z, to_p.x) if to_p.length_squared() > 0.001 else (0.0 if cur_skater.home_team else PI)
		var draw_side: float = 1.0 if cur_skater.home_team else -1.0
		if auto_faceoff_cooldown > 0.0:
			auto_faceoff_cooldown = maxf(0.0, auto_faceoff_cooldown - delta)
		if auto_faceoff_swing_timer > 0.0:
			auto_faceoff_swing_timer = maxf(0.0, auto_faceoff_swing_timer - delta)
		var pressed_draw: bool = is_action_just_pressed_custom("pass") or is_action_just_pressed_custom("shoot") or is_action_just_pressed_custom("check")
		if pressed_draw:
			if puck_node.freeze:
				auto_faceoff_cooldown = 0.65
			elif auto_faceoff_cooldown <= 0.0:
				auto_faceoff_swing_timer = 0.26
		if auto_faceoff_swing_timer > 0.0:
			cur_skater.set_stick_control(wrapf(p_ang - 1.15 * draw_side, -PI, PI), 1.55, 0.0, 0.0)
		else:
			cur_skater.set_stick_control(wrapf(p_ang + 0.55 * draw_side, -PI, PI), 1.35, 0.0, 0.0)
		return

	if cur_skater.stick:
		cur_skater.stick.suppress_aim_reticle = false
	var cam_axes: Dictionary = _get_camera_basis_xz()
	_update_stick_aim_from_input(cur_skater, cam_axes)


func _physics_process(_delta: float) -> void:
	_update_buttons()
	var hide_indicator: bool = false
	var allow_swap: bool = true
	if Globals.manager and Globals.manager.anim_manager:
		var phase = Globals.manager.anim_manager.current_phase
		if phase == AnimationManager.Phase.POST_PERIOD_SKATE_OUT \
				or phase == AnimationManager.Phase.POST_PERIOD_WAIT \
				or phase == AnimationManager.Phase.INTERMISSION_MITES \
				or phase == AnimationManager.Phase.PRE_PERIOD_SKATE \
				or phase == AnimationManager.Phase.PRE_PERIOD_LERP \
				or phase == AnimationManager.Phase.SHOOTOUT_SETUP \
				or phase == AnimationManager.Phase.SHOOTOUT_RESULT:
			hide_indicator = true
		if phase == AnimationManager.Phase.FIGHT \
				or phase == AnimationManager.Phase.INTERMISSION_MITES \
				or phase == AnimationManager.Phase.SHOOTOUT_SETUP \
				or phase == AnimationManager.Phase.SHOOTOUT_ACTIVE \
				or phase == AnimationManager.Phase.SHOOTOUT_RESULT:
			allow_swap = false

	if hide_indicator or skater == null or not is_instance_valid(skater):
		visible = false
		_hide_aim_arrow()
	else:
		visible = true
		global_position = Vector3(skater.global_position.x, 0.0, skater.global_position.z)
		if not is_auto_stick_active_for(skater) or not (skater is Skater) or not skater.charging or skater.anim_state != "" or skater.knocked_over > Globals.ticks or (Globals.manager != null and Globals.manager.is_replay):
			_hide_aim_arrow()
			if skater is Skater and (not is_auto_stick_active_for(skater) or skater.anim_state != "" or skater.knocked_over > Globals.ticks):
				power = 0.0
				skater.charging = false
				if skater.anim_state != "" or skater.knocked_over > Globals.ticks:
					auto_swing_timer = 0.0
		if stamina_bar_fill != null and "health" in skater and "statbook" in skater and skater.statbook and skater.statbook.max_health > 0.0:
			var ratio: float = clampf(skater.health / skater.statbook.max_health, 0.0, 1.0)
			stamina_bar_fill.scale.x = maxf(0.01, ratio)
			if stamina_fill_mat:
				stamina_fill_mat.albedo_color = Color(0.95, 0.25, 0.2).lerp(Color(0.25, 0.95, 0.35), ratio)

	if skater == null or not is_instance_valid(skater):
		return

	if allow_swap and is_action_just_pressed_custom("swap"):
		var team_node: String = "Team1" if skater.home_team else "Team2"
		var tnode := Globals.manager.get_node_or_null(team_node)
		if tnode == null:
			return
		var siblings: Array = tnode.get_children()
		if Globals.allow_goalie_control and Globals.manager:
			for child in Globals.manager.get_children():
				if child is Goalie and child.home_team == skater.home_team and not child.pulled:
					if not siblings.has(child):
						siblings.append(child)

		var num_siblings: int = siblings.size()
		var current_idx: int = siblings.find(skater)
		for i in range(1, num_siblings):
			var idx: int = (current_idx + i) % num_siblings
			var newskater = siblings[idx]
			if newskater is Skater and newskater.is_out_of_play():
				continue
			if ("ghost" in newskater) and newskater.ghost == null:
				if skater.has_method("release_grab"):
					skater.release_grab()
				if skater is Skater:
					skater.drop_puck(0.0)
					skater.charging = false
				if "sprinting" in skater:
					skater.sprinting = false
				power = 0.0
				auto_swing_timer = 0.0
				_hide_aim_arrow()
				skater.ghost = null
				newskater.ghost = self
				skater = newskater
				return


func _can_auto_acquire_puck(cur_skater: Skater, p: Puck) -> bool:
	if not is_auto_stick_enabled():
		return false
	if cur_skater == null or not is_instance_valid(cur_skater):
		return false
	if cur_skater.puck != null:
		return false
	if cur_skater.anim_state != "" or cur_skater.is_out_of_play():
		return false
	if cur_skater.knocked_over > Globals.ticks or cur_skater.checking > Globals.ticks:
		return false
	if Globals.manager != null and not Globals.manager.is_practice and Globals.manager.anim_manager != null:
		var ph: int = Globals.manager.anim_manager.current_phase
		if ph != AnimationManager.Phase.PLAYING and ph != AnimationManager.Phase.SHOOTOUT_ACTIVE:
			return false
	if p == null or not is_instance_valid(p) or not p.visible or p.freeze or not p.colidable:
		return false
	if p.posessor != null:
		return false
	if p.global_position.y > 0.48:
		return false
	if not p.can_auto_control_by_skater(cur_skater.get_instance_id()):
		return false
	var p_spd: float = p.linear_velocity.length()
	var is_teammate_pass: bool = (p.last_touch_skater != null and is_instance_valid(p.last_touch_skater) and p.last_touch_skater.home_team == cur_skater.home_team)
	if p_spd > 18.0 and not is_teammate_pass:
		return false
	return true


func try_acquire_puck_from_stick(cur_skater: Skater, p: Puck) -> bool:
	if not _can_auto_acquire_puck(cur_skater, p):
		return false
	var prev_spd: float = p.linear_velocity.length()
	p.assign_auto_posessor(cur_skater)
	if prev_spd > 3.0:
		Globals.play_sound_at("HitSlow", p.global_position, true)
	return true


func _get_best_pass_target(cur_skater: Skater, input_dir: Vector3) -> Skater:
	var best_teammate: Skater = null
	var min_angle: float = INF
	var aim_xz := Vector2(input_dir.x, input_dir.z)
	if aim_xz.length_squared() < 0.01:
		aim_xz = Vector2(cur_skater.facing_dir.x, cur_skater.facing_dir.z)
	if aim_xz.length_squared() < 0.01:
		aim_xz = Vector2(1.0 if cur_skater.home_team else -1.0, 0.0)
	aim_xz = aim_xz.normalized()

	for node in get_tree().get_nodes_in_group("skaters"):
		if node is Skater and node.home_team == cur_skater.home_team and node != cur_skater and not node.is_out_of_play():
			var to_node := Vector2(node.global_position.x - cur_skater.global_position.x, node.global_position.z - cur_skater.global_position.z)
			if to_node.length_squared() < 0.01:
				continue
			var ang: float = absf(aim_xz.angle_to(to_node.normalized()))
			if ang < min_angle:
				min_angle = ang
				best_teammate = node
	return best_teammate


func _get_pass_direction(shooter: Skater, teammate: Skater) -> Vector3:
	const PASS_POWER: float = 0.5
	var snap_p: float = shooter.statbook.snap_power if shooter.statbook != null else 0.3
	var shot_p: float = shooter.statbook.shot_power if shooter.statbook != null else 1.0
	var pass_speed: float = clampf(15.5 * (snap_p + (1.0 - snap_p) * PASS_POWER) * shot_p, 9.5, 16.0)
	var origin: Vector3 = shooter.puck.global_position if (shooter.puck != null and is_instance_valid(shooter.puck)) else shooter.global_position
	var to_target := Vector3(teammate.global_position.x - origin.x, 0.0, teammate.global_position.z - origin.z)
	var dist: float = to_target.length()
	if dist < 0.01:
		return shooter.facing_dir
	var flight_time: float = clampf(dist / maxf(pass_speed, 1.0), 0.0, 0.85)
	var mate_vel := Vector3(teammate.linear_velocity.x, 0.0, teammate.linear_velocity.z)
	var predicted: Vector3 = to_target + mate_vel * (flight_time * 0.65)
	return predicted.normalized() if predicted.length_squared() > 0.01 else to_target.normalized()


func _trigger_auto_swing(cur_skater: Skater, target_dir: Vector3, loft: float) -> void:
	var dir_xz := Vector3(target_dir.x, 0.0, target_dir.z)
	if dir_xz.length_squared() < 0.001:
		dir_xz = Vector3(cur_skater.facing_dir.x, 0.0, cur_skater.facing_dir.z)
	var base_ang: float = atan2(dir_xz.z, dir_xz.x)
	auto_swing_follow_angle = wrapf(base_ang + 0.65, -PI, PI)
	auto_swing_loft = clampf(loft, 0.0, 1.0)
	auto_swing_timer = 0.22


func _call_ai_teammate_for_pass(cur_skater: Skater) -> void:
	var active_pucks: Array[Puck] = []
	for pnode in get_tree().get_nodes_in_group("pucks"):
		if pnode is Puck and pnode.visible and not pnode.freeze:
			active_pucks.append(pnode as Puck)
	if active_pucks.is_empty():
		return
	var best_mate: Skater = null
	var best_d: float = 3.2
	for node in get_tree().get_nodes_in_group("skaters"):
		if node is Skater and node != cur_skater and node.home_team == cur_skater.home_team and node.ghost == null and not node.is_out_of_play():
			for p_item in active_pucks:
				var d: float = node.global_position.distance_to(p_item.global_position)
				if d < best_d:
					best_d = d
					best_mate = node
	if best_mate != null:
		best_mate.request_pass_to(cur_skater)


func _handle_auto_stick(delta: float, cur_skater: Skater, world_move: Vector3) -> void:
	if cur_skater.stick:
		cur_skater.stick.suppress_aim_reticle = true
	auto_faceoff_cooldown = 0.0
	auto_faceoff_swing_timer = 0.0

	if cur_skater.puck != null and (not is_instance_valid(cur_skater.puck) or cur_skater.puck.posessor != cur_skater):
		cur_skater.puck = null

	# Gain control of nearby loose puck automatically (On Always mode only)
	if cur_skater.puck == null and get_auto_stick_mode() == Globals.AutoStickMode.ON_ALWAYS:
		var closest_p: Puck = null
		var best_dist: float = INF
		var sk_xz := Vector2(cur_skater.global_position.x, cur_skater.global_position.z)
		var blade_pos: Vector3 = cur_skater.stick.get_blade_world_position() if cur_skater.stick else cur_skater.global_position
		var blade_xz := Vector2(blade_pos.x, blade_pos.z)
		for node in get_tree().get_nodes_in_group("pucks"):
			if not (node is Puck):
				continue
			var p_item: Puck = node as Puck
			if not _can_auto_acquire_puck(cur_skater, p_item):
				continue
			var p_xz := Vector2(p_item.global_position.x, p_item.global_position.z)
			var d_sk: float = sk_xz.distance_to(p_xz)
			var d_bl: float = blade_xz.distance_to(p_xz)
			if (d_sk <= 1.65 or d_bl <= 0.72) and d_sk < best_dist:
				best_dist = d_sk
				closest_p = p_item
		if closest_p != null:
			try_acquire_puck_from_stick(cur_skater, closest_p)

	# Pass button: pass to aimed teammate when holding puck, or call for pass when off-puck
	if is_action_just_pressed_custom("pass"):
		if cur_skater.puck != null:
			power = 0.0
			cur_skater.charging = false
			_hide_aim_arrow()
			var teammate: Skater = _get_best_pass_target(cur_skater, world_move)
			var pass_dir: Vector3
			if teammate != null:
				pass_dir = _get_pass_direction(cur_skater, teammate)
			elif world_move.length_squared() > 0.01:
				pass_dir = world_move.normalized()
			else:
				pass_dir = cur_skater.facing_dir
			_trigger_auto_swing(cur_skater, pass_dir, 0.12)
			cur_skater.pass_auto(pass_dir, 0.5, teammate)
		else:
			_call_ai_teammate_for_pass(cur_skater)

	# Shoot button: hold to aim & charge with arrow (like ../hockey), release to fire!
	if is_action_just_pressed_custom("shoot") or (is_action_pressed_custom("shoot") and not cur_skater.charging):
		if world_move.length_squared() > 0.01:
			shot_dir = world_move.normalized()
		elif cur_skater.facing_dir.length_squared() > 0.01:
			shot_dir = Vector3(cur_skater.facing_dir.x, 0.0, cur_skater.facing_dir.z).normalized()
		else:
			shot_dir = Vector3(1.0 if cur_skater.home_team else -1.0, 0.0, 0.0)

	if not is_action_pressed_custom("shoot"):
		cur_skater.impulse(world_move.x, world_move.z)
		cur_skater.charging = false
		_hide_aim_arrow()
	else:
		if world_move.length_squared() > 0.01:
			var cur_ang: float = atan2(shot_dir.z, shot_dir.x)
			var tgt_ang: float = atan2(world_move.z, world_move.x)
			var next_ang: float = lerp_angle(cur_ang, tgt_ang, clampf(delta * 7.5, 0.0, 1.0))
			shot_dir = Vector3(cos(next_ang), 0.0, sin(next_ang))
		power = clampf(power + delta * 1.8, 0.0, 1.0)
		cur_skater.charging = true
		cur_skater.facing_dir = cur_skater.facing_dir.lerp(shot_dir, clampf(delta * 12.0, 0.0, 1.0)).normalized()
		_update_aim_arrow_3d(shot_dir, power)

	if is_action_just_released_custom("shoot"):
		if cur_skater.puck != null:
			_trigger_auto_swing(cur_skater, shot_dir, clampf(power * 0.85, 0.10, 0.90))
			cur_skater.shoot_auto(shot_dir, power)
		power = 0.0
		cur_skater.charging = false
		_hide_aim_arrow()

	# Automated stickhandling & 3D stick animation
	if auto_swing_timer > 0.0:
		auto_swing_timer = maxf(0.0, auto_swing_timer - delta)
		cur_skater.set_stick_control(auto_swing_follow_angle, 1.58, auto_swing_loft, 0.0)
	elif cur_skater.puck != null and is_instance_valid(cur_skater.puck):
		var carry_dir: Vector3 = shot_dir if cur_skater.charging else Vector3(cur_skater.facing_dir.x, 0.0, cur_skater.facing_dir.z)
		if carry_dir.length_squared() < 0.001:
			carry_dir = Vector3(1.0 if cur_skater.home_team else -1.0, 0.0, 0.0)
		else:
			carry_dir = carry_dir.normalized()
		var side_dir := Vector3(-carry_dir.z, 0.0, carry_dir.x)
		var horiz_spd: float = Vector2(cur_skater.linear_velocity.x, cur_skater.linear_velocity.z).length()
		var dribble_lat: float = 0.22
		if not cur_skater.charging:
			auto_dribble_phase += delta * (4.0 + clampf(horiz_spd * 0.45, 0.0, 4.0))
			dribble_lat = sin(auto_dribble_phase) * clampf(0.10 + horiz_spd * 0.022, 0.10, 0.28)
		var carry_dist: float = 1.24 if cur_skater.charging else 1.18
		var sk_xz := Vector3(cur_skater.global_position.x, 0.0, cur_skater.global_position.z)
		var pocket: Vector3 = sk_xz + carry_dir * carry_dist + side_dir * dribble_lat
		var max_x: float = Globals.RINK_HALF_LENGTH - 0.55
		var max_z: float = Globals.RINK_HALF_WIDTH - 0.55
		pocket.x = clampf(pocket.x, -max_x, max_x)
		pocket.z = clampf(pocket.z, -max_z, max_z)
		pocket.y = Puck.PUCK_HEIGHT * 0.5 + 0.008
		cur_skater.puck.set_auto_carry_target(pocket)

		var to_pocket: Vector3 = pocket - sk_xz
		var pocket_ang: float = atan2(to_pocket.z, to_pocket.x)
		var pocket_reach: float = clampf(to_pocket.length(), Stick3D.MIN_REACH, Stick3D.MAX_REACH)
		if cur_skater.charging:
			var windup_offset: float = lerpf(0.28, 1.05, power)
			var windup_ang: float = wrapf(pocket_ang - windup_offset, -PI, PI)
			cur_skater.set_stick_control(windup_ang, clampf(pocket_reach + power * 0.25, Stick3D.MIN_REACH, Stick3D.MAX_REACH), power * 0.75, power * 0.45)
		else:
			cur_skater.set_stick_control(pocket_ang, pocket_reach, 0.0, 0.0)
	else:
		# Off-puck: hold stick naturally toward nearby puck (or ready in facing direction)
		if cur_skater.charging:
			var base_ang: float = atan2(shot_dir.z, shot_dir.x)
			var windup_ang: float = wrapf(base_ang - lerpf(0.35, 1.05, power), -PI, PI)
			cur_skater.set_stick_control(windup_ang, lerpf(1.25, 1.55, power), power * 0.75, power * 0.40)
		else:
			var near_puck: Puck = Globals.get_closest_active_puck(cur_skater.global_position)
			var aimed_at_puck: bool = false
			if near_puck != null and near_puck.visible and not near_puck.freeze and cur_skater.global_position.distance_to(near_puck.global_position) < 4.5:
				var to_p: Vector3 = near_puck.global_position - cur_skater.global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.01:
					cur_skater.set_stick_control(atan2(to_p.z, to_p.x), clampf(to_p.length(), 1.05, 1.55), 0.0, 0.0)
					aimed_at_puck = true
			if not aimed_at_puck:
				var f: Vector3 = cur_skater.facing_dir
				var f_ang: float = atan2(f.z, f.x) if f.length_squared() > 0.01 else (0.0 if cur_skater.home_team else PI)
				cur_skater.set_stick_control(wrapf(f_ang + 0.18, -PI, PI), Stick3D.DEFAULT_REACH, 0.0, 0.0)

	if cur_skater.stick:
		stick_world_angle = cur_skater.stick.current_angle
		_stick_initialized = true


func handle(delta: float, cur_skater) -> void:
	self.skater = cur_skater
	if cur_skater is Skater and (cur_skater.anim_state == "fighting" or cur_skater.anim_state == "fight_spectate"):
		_hide_aim_arrow()
		power = 0.0
		auto_swing_timer = 0.0
		cur_skater.charging = false
		return

	var cam_axes: Dictionary = _get_camera_basis_xz()
	var cam_fwd: Vector3 = cam_axes["fwd"]
	var cam_right: Vector3 = cam_axes["right"]

	var move_x: float = get_axis_custom("skate_x")
	var move_y: float = get_axis_custom("skate_y")
	var world_move: Vector3 = cam_right * move_x + cam_fwd * (-move_y)
	if world_move.length_squared() > 1.0:
		world_move = world_move.normalized()

	if is_action_just_pressed_custom("check"):
		cur_skater.do_check()

	if is_action_pressed_custom("grab"):
		cur_skater.do_grab(is_action_just_pressed_custom("grab"))
	if is_action_just_released_custom("grab"):
		if cur_skater.has_method("release_grab"):
			cur_skater.release_grab()

	if "sprinting" in cur_skater:
		cur_skater.sprinting = is_action_pressed_custom("sprint")

	if cur_skater is Skater and cur_skater.puck != null and (not is_instance_valid(cur_skater.puck) or cur_skater.puck.posessor != cur_skater):
		cur_skater.puck = null

	if cur_skater is Skater and is_auto_stick_active_for(cur_skater):
		_handle_auto_stick(delta, cur_skater, world_move)
		return

	_hide_aim_arrow()
	power = 0.0
	if cur_skater is Skater:
		cur_skater.charging = false

	# Call for pass from AI teammate (they physically swing their stick to pass to you!)
	if cur_skater is Skater and is_action_just_pressed_custom("pass"):
		_call_ai_teammate_for_pass(cur_skater)

	# Skating impulse in 3D camera-relative XZ plane
	cur_skater.impulse(world_move.x, world_move.z)

	# Purely manual 3D stick angle/reach/loft control (or brief follow-through right after an Auto-Stick shot/pass)
	if cur_skater is Skater:
		if auto_swing_timer > 0.0:
			auto_swing_timer = maxf(0.0, auto_swing_timer - delta)
			if cur_skater.stick:
				cur_skater.stick.suppress_aim_reticle = true
			cur_skater.set_stick_control(auto_swing_follow_angle, 1.58, auto_swing_loft, 0.0)
			stick_world_angle = auto_swing_follow_angle
			_stick_initialized = true
		else:
			if cur_skater.stick:
				cur_skater.stick.suppress_aim_reticle = false
			_update_stick_aim_from_input(cur_skater, cam_axes)
			# If skating slowly, gently face toward stick aim so body posture follows stickhandling
			if world_move.length_squared() < 0.04:
				var aim_dir := Vector3(cos(stick_world_angle), 0.0, sin(stick_world_angle))
				cur_skater.facing_dir = cur_skater.facing_dir.lerp(aim_dir, 0.14).normalized()
