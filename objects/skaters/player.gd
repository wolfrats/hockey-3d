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

# 3D on-ice player ring & stamina bar
var ring_mesh: MeshInstance3D = null
var ring_mat: StandardMaterial3D = null
var stamina_bar_bg: MeshInstance3D = null
var stamina_bar_fill: MeshInstance3D = null
var stamina_fill_mat: StandardMaterial3D = null


func _ready() -> void:
	_build_indicator_3d()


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


func handle_faceoff_stick(_delta: float, cur_skater: Skater, _puck_node: Puck) -> void:
	self.skater = cur_skater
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
	else:
		visible = true
		global_position = Vector3(skater.global_position.x, 0.0, skater.global_position.z)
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
				if "sprinting" in skater:
					skater.sprinting = false
				skater.ghost = null
				newskater.ghost = self
				skater = newskater
				return


func handle(_delta: float, cur_skater) -> void:
	self.skater = cur_skater
	if cur_skater is Skater and (cur_skater.anim_state == "fighting" or cur_skater.anim_state == "fight_spectate"):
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

	# Call for pass from AI teammate (they physically swing their stick to pass to you!)
	if cur_skater is Skater and is_action_just_pressed_custom("pass"):
		var active_pucks: Array[Puck] = []
		for pnode in get_tree().get_nodes_in_group("pucks"):
			if pnode is Puck and pnode.visible and not pnode.freeze:
				active_pucks.append(pnode as Puck)
		if not active_pucks.is_empty():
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

	# Skating impulse in 3D camera-relative XZ plane
	cur_skater.impulse(world_move.x, world_move.z)

	# Purely manual 3D stick angle/reach/loft control!
	if cur_skater is Skater:
		_update_stick_aim_from_input(cur_skater, cam_axes)
		# If skating slowly, gently face toward stick aim so body posture follows stickhandling
		if world_move.length_squared() < 0.04:
			var aim_dir := Vector3(cos(stick_world_angle), 0.0, sin(stick_world_angle))
			cur_skater.facing_dir = cur_skater.facing_dir.lerp(aim_dir, 0.14).normalized()
