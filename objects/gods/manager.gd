class_name Manager
extends Node3D

signal shot(team: bool, position: Vector3, vector: Vector3)

const FAN_SCENE = preload("res://objects/environment/fan.tscn")
const PUCK_SCENE = preload("res://objects/environment/puck.tscn")
const PAUSE_MENU_SCRIPT = preload("res://objects/gods/pause_menu.gd")
const FIGHT_CONTROLLER_SCRIPT = preload("res://objects/gods/fight_controller.gd")
const MITES_CONTROLLER_SCRIPT = preload("res://objects/gods/mites_controller.gd")

@export var is_practice: bool = false
var match_mode: int = Globals.MatchMode.MODE_5V5
var skaters_per_team: int = 5
var puck_count: int = 1
var last_scoring_puck: Puck = null
var home_score: int = 0
var away_score: int = 0
var current_period: int = 1

var time_remaining: float = 0.0
var ot_is_3v3: bool = false

var ui_layer: CanvasLayer
var score_label: Label
var timer_label: Label
var period_label: Label
var hud_hint_label: Label
var puck_pointer_label: Label
var puck_pointer_labels: Array[Label] = []
var anim_manager: AnimationManager
var main_camera: Camera3D
var pause_menu: PauseMenu = null
var fight_controller: FightController = null
var mites_controller: MitesController = null
var ice_spray_pool: IceSpray3D = null

# Third-person camera state
enum CameraMode {
	THIRD_PERSON_FOLLOW,
	THIRD_PERSON_PUCK_LOCK,
	BROADCAST_3D,
}
var camera_mode: CameraMode = CameraMode.THIRD_PERSON_FOLLOW
var cam_yaw: float = 0.0 # Direction camera looks in XZ: (cos(yaw), 0, sin(yaw))
var cam_pitch: float = 0.46 # Radians elevation angle above skater
var cam_distance: float = 8.6
var cam_current_pos: Vector3 = Vector3(-12.0, 6.0, 0.0)
var cam_current_look: Vector3 = Vector3(0.0, 0.9, 0.0)
var cam_shake: float = 0.0
var _cam_initialized: bool = false
var _cam_orbiting: bool = false

# Power play / status / broadcast banner UI
var pp_panel: PanelContainer = null
var pp_label: Label = null
var toast_panel: PanelContainer = null
var toast_label: Label = null
var toast_timer: float = 0.0
var goal_banner_panel: PanelContainer = null
var goal_banner_title: Label = null
var goal_banner_sub: HBoxContainer = null
var goal_banner_accent: ColorRect = null

# Delayed penalty state
var delayed_penalty_offender: Skater = null
var delayed_penalty_ref: Referee = null
var delayed_penalty_duration: float = 30.0
var delayed_penalty_pulled_goalie: Goalie = null

# Fight cooldown
var fight_cooldown: float = 10.0

# Shootout state
var shootout_active: bool = false
var shootout_round: int = 1
var shootout_turn_home: bool = true
var shootout_home_goals: int = 0
var shootout_away_goals: int = 0
var shootout_home_results: Array[String] = []
var shootout_away_results: Array[String] = []
var shootout_home_idx: int = 0
var shootout_away_idx: int = 0
var shootout_shooter: Skater = null
var shootout_shot_clock: float = 12.0
var shootout_puck_released_timer: float = 0.0
var shootout_goalie_touched: bool = false
var shootout_panel: PanelContainer = null
var shootout_label: Label = null

# 3D Replay state
var replay_buffer: Array = []
var is_replay: bool = false
var replay_index: int = 0
var replay_label: Label = null
var replay_skip_margin: MarginContainer = null
var replay_skip_container: HBoxContainer = null
var replay_skipped_devices: Dictionary = {}


func _enter_tree() -> void:
	Globals.manager = self


func _ready() -> void:
	main_camera = Camera3D.new()
	main_camera.name = "MainCamera3D"
	main_camera.fov = 62.0
	main_camera.near = 0.1
	main_camera.far = 220.0
	add_child(main_camera)
	main_camera.make_current()

	pause_menu = PAUSE_MENU_SCRIPT.new()
	pause_menu.manager = self
	add_child(pause_menu)

	ice_spray_pool = IceSpray3D.new()
	ice_spray_pool.name = "IceSprayPool3D"
	add_child(ice_spray_pool)

	if not is_practice:
		Globals.clear_match_stats()
		_apply_match_mode_setup()

	setup_multiplayer()

	setup_ui()

	if not is_practice:
		time_remaining = Globals.period_length
		anim_manager = AnimationManager.new()
		add_child(anim_manager)
		fight_controller = FIGHT_CONTROLLER_SCRIPT.new()
		add_child(fight_controller)
		mites_controller = MITES_CONTROLLER_SCRIPT.new()
		add_child(mites_controller)
	else:
		if score_label:
			score_label.text = "PRACTICE RINK"
		if period_label:
			period_label.text = "Free Skate"
		if timer_label:
			timer_label.text = ""

	_spawn_3d_crowd()


func is_shootout_only() -> bool:
	return not is_practice and match_mode == Globals.MatchMode.MODE_SHOOTOUT


func get_active_skater_limit() -> int:
	if is_overtime_3v3():
		return 3
	return skaters_per_team


func _apply_match_mode_setup() -> void:
	match_mode = Globals.get_effective_match_mode()
	Globals.match_mode_played = match_mode
	skaters_per_team = Globals.get_mode_skaters_per_team(match_mode)
	puck_count = Globals.get_mode_puck_count(match_mode)
	last_scoring_puck = null

	for team_name in ["Team1", "Team2"]:
		var team_node := get_node_or_null(team_name)
		if team_node == null:
			continue
		var children := team_node.get_children()
		for i in range(children.size()):
			if children[i] is Skater:
				var sk: Skater = children[i] as Skater
				sk.set_ot_benched(i >= skaters_per_team)
				# Center the lone defenseman symmetrically in 4v4
				if skaters_per_team == 4 and i == 3:
					sk.base_initial_position.z = 0.0
					sk.initial_position.z = 0.0
					sk.global_position.z = 0.0

	if puck_count > 1:
		var pucks_node := get_node_or_null("Pucks")
		if pucks_node != null:
			var existing_pucks: Array[Puck] = []
			for child in pucks_node.get_children():
				if child is Puck:
					existing_pucks.append(child as Puck)
			while existing_pucks.size() < puck_count:
				var extra_puck: Puck = PUCK_SCENE.instantiate() as Puck
				extra_puck.name = "Puck%d" % (existing_pucks.size() + 1)
				pucks_node.add_child(extra_puck)
				existing_pucks.append(extra_puck)
			for i in range(existing_pucks.size()):
				var z_off: float = (float(i) - float(existing_pucks.size() - 1) * 0.5) * 0.90
				var p_init := Vector3(0.0, 0.06, z_off)
				existing_pucks[i].initial_position = p_init
				existing_pucks[i].home(p_init)
				if i == 1 and existing_pucks[i].has_method("set_ring_color"):
					existing_pucks[i].set_ring_color(Color(1.0, 0.62, 0.14))


func _spawn_3d_crowd() -> void:
	var crowd_root := Node3D.new()
	crowd_root.name = "Crowd3D"
	add_child(crowd_root)

	# North & South tiered stands
	for row in range(3):
		var y_pos: float = 0.85 + float(row) * 0.95
		var z_dist: float = Globals.RINK_HALF_WIDTH + 3.2 + float(row) * 1.9
		for xi in range(-26, 27, 3):
			# Keep clear of bench openings
			if row == 0 and absf(float(xi)) < 11.0:
				continue
			for sz in [-1.0, 1.0]:
				var fan: Fan = FAN_SCENE.instantiate()
				fan.position = Vector3(float(xi) + randf_range(-0.4, 0.4), y_pos, sz * z_dist)
				crowd_root.add_child(fan)

	# East & West end stands
	for row in range(2):
		var y_pos: float = 0.85 + float(row) * 0.95
		var x_dist: float = Globals.RINK_HALF_LENGTH + 2.6 + float(row) * 1.9
		for zi in range(-12, 13, 3):
			for sx in [-1.0, 1.0]:
				var fan: Fan = FAN_SCENE.instantiate()
				fan.side = true
				fan.position = Vector3(sx * x_dist, y_pos, float(zi) + randf_range(-0.4, 0.4))
				crowd_root.add_child(fan)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.physical_keycode == KEY_C:
			cycle_camera_mode()
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and not event.is_echo():
		if event.button_index == JOY_BUTTON_RIGHT_STICK:
			cycle_camera_mode()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_cam_orbiting = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_distance = clampf(cam_distance - 0.65, 5.8, 13.5)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_distance = clampf(cam_distance + 0.65, 5.8, 13.5)
	elif event is InputEventMouseMotion and _cam_orbiting:
		cam_yaw = wrapf(cam_yaw + event.relative.x * 0.0055, -PI, PI)
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.004, 0.24, 0.92)


func cycle_camera_mode() -> void:
	camera_mode = ((int(camera_mode) + 1) % 3) as CameraMode
	var labels := ["3rd-Person Follow", "3rd-Person Puck Lock", "Broadcast 3D"]
	show_banner("CAMERA: %s" % labels[int(camera_mode)], Color(0.35, 0.85, 1.0), 1.6)
	_update_hud_hint()


func add_camera_shake(amount: float) -> void:
	cam_shake = minf(0.65, cam_shake + amount)


func spawn_ice_spray(origin: Vector3, direction: Vector3, count: int = 12, speed: float = 4.0) -> void:
	if ice_spray_pool == null or not is_instance_valid(ice_spray_pool):
		ice_spray_pool = IceSpray3D.new()
		ice_spray_pool.name = "IceSprayPool3D"
		add_child(ice_spray_pool)
	ice_spray_pool.emit_burst(origin, direction, count, speed)


func get_rink_builder() -> RinkBuilder3D:
	var parent_node := get_parent()
	if parent_node != null:
		var rb := parent_node.get_node_or_null("RinkBuilder3D") as RinkBuilder3D
		if rb != null:
			return rb
	return null


func toggle_pause() -> void:
	if pause_menu == null:
		return
	if pause_menu.visible:
		pause_menu.close_menu()
	else:
		pause_menu.open_menu()


func setup_multiplayer() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_update_players()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_update_players()


func _update_players() -> void:
	var ghosts_node = get_node_or_null("Ghosts")
	if not ghosts_node:
		return
	var player1 = ghosts_node.get_node_or_null("Player")
	if not player1:
		return

	var active_devices: Array = Globals.player_devices.duplicate()
	if active_devices.size() == 0:
		var joypads := Input.get_connected_joypads()
		for joy_id in joypads:
			if active_devices.size() < 4:
				active_devices.append(joy_id)
		if active_devices.size() == 0:
			active_devices.append(Globals.DEVICE_KEYBOARD_1)

	var current_players: Array = []
	for child in ghosts_node.get_children():
		if child.name.begins_with("Player"):
			current_players.append(child)

	for i in range(current_players.size(), active_devices.size()):
		var new_player = player1.duplicate()
		new_player.name = "Player" + str(i + 1)
		ghosts_node.add_child(new_player)
		current_players.append(new_player)

	var team1 = get_node_or_null("Team1")
	var team2 = get_node_or_null("Team2")
	var home_skaters: Array = team1.get_children() if team1 else []
	var away_skaters: Array = team2.get_children() if team2 else []

	var all_team_skaters: Array = home_skaters + away_skaters
	for child in get_children():
		if child is Goalie:
			all_team_skaters.append(child)
	for skater in all_team_skaters:
		skater.ghost = null

	var home_assigned_count: int = 0
	var away_assigned_count: int = 0
	for i in range(current_players.size()):
		var p = current_players[i]
		if i < active_devices.size():
			p.device_id = active_devices[i]
			p.player_index = i
			p.set_color(Globals.player_colors[i % Globals.player_colors.size()])
			var team_choice: int = 0
			if i < Globals.player_teams.size():
				team_choice = Globals.player_teams[i]

			if team_choice == 0:
				while home_assigned_count < home_skaters.size() and home_skaters[home_assigned_count].ot_benched:
					home_assigned_count += 1
				if home_assigned_count < home_skaters.size():
					home_skaters[home_assigned_count].ghost = p
					p.skater = home_skaters[home_assigned_count]
					home_assigned_count += 1
			else:
				while away_assigned_count < away_skaters.size() and away_skaters[away_assigned_count].ot_benched:
					away_assigned_count += 1
				if away_assigned_count < away_skaters.size():
					away_skaters[away_assigned_count].ghost = p
					p.skater = away_skaters[away_assigned_count]
					away_assigned_count += 1
		else:
			p.device_id = -1

	if is_replay:
		update_replay_skip_ui()
	_update_hud_hint()


func get_active_players() -> Array:
	var players: Array = []
	var ghosts_node = get_node_or_null("Ghosts")
	if not ghosts_node:
		return players
	for child in ghosts_node.get_children():
		if child.name.begins_with("Player") and child.device_id != -1:
			players.append(child)
	return players


func _team_has_human(is_home: bool) -> bool:
	var team_target: int = 0 if is_home else 1
	for p in get_active_players():
		var idx: int = p.player_index
		var choice: int = Globals.player_teams[idx] if (idx >= 0 and idx < Globals.player_teams.size()) else 0
		if choice == team_target:
			return true
	return false


func get_team_goalie(is_home: bool) -> Goalie:
	for child in get_children():
		if child is Goalie and child.home_team == is_home:
			return child
	return null


func is_extra_attacker(skater: Skater) -> bool:
	if skater == null:
		return false
	for child in get_children():
		if child is Goalie and child.extra_attacker == skater:
			return true
	return false


func _get_primary_human_is_home() -> bool:
	if _team_has_human(true):
		return true
	if _team_has_human(false):
		return false
	return true


func is_human_goalie_pulled() -> bool:
	var g := get_team_goalie(_get_primary_human_is_home())
	return g != null and g.pulled


func toggle_human_goalie_pull() -> String:
	var is_home: bool = _get_primary_human_is_home()
	var g := get_team_goalie(is_home)
	if g == null:
		return "Goalie not found."
	if g.pulled:
		g.return_to_net()
		return "Goalie returned to net."
	g.pull()
	var tname: String = StatBook.TEAMS[Globals.home_team_index if is_home else Globals.away_team_index]["name"]
	show_banner("EMPTY NET! %s pulls the goalie!" % tname, Color(1.0, 0.7, 0.15), 2.5)
	return "Goalie pulled! Extra attacker on ice."


func call_human_line_change() -> int:
	var is_home: bool = _get_primary_human_is_home()
	var team_node := get_node_or_null("Team1" if is_home else "Team2")
	var bench := get_parent().get_node_or_null("HomeBench" if is_home else "AwayBench")
	if team_node == null:
		return 0
	var count: int = 0
	for child in team_node.get_children():
		if child is Skater and not child.is_out_of_play() and child.anim_state == "":
			child.start_bench_swap(bench)
			count += 1
	return count


func _check_ai_late_goalie_pull() -> void:
	if current_period != 3 or delayed_penalty_offender != null or shootout_active:
		return
	if time_remaining > 45.0 or time_remaining <= 2.0:
		return
	for is_home in [true, false]:
		if _team_has_human(is_home):
			continue
		var g := get_team_goalie(is_home)
		if g == null:
			continue
		var my_score: int = home_score if is_home else away_score
		var opp_score: int = away_score if is_home else home_score
		var deficit: int = opp_score - my_score
		if deficit >= 1 and deficit <= 2 and not g.pulled:
			g.pull()
			var tname: String = StatBook.TEAMS[Globals.home_team_index if is_home else Globals.away_team_index]["name"]
			show_banner("EMPTY NET! %s pulls the goalie!" % tname, Color(1.0, 0.65, 0.1), 3.0)
		elif (deficit <= 0 or deficit >= 3) and g.pulled:
			g.return_to_net()


# --- Delayed Penalties & Power Play ---

func call_penalty_on_skater(offender: Skater, ref: Referee, duration: float = 30.0) -> void:
	if is_practice or anim_manager == null or anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return
	if delayed_penalty_offender != null:
		return

	var offending_touched_puck: bool = false
	for p in get_tree().get_nodes_in_group("pucks"):
		if p is Puck and p.last_touch_skater != null and is_instance_valid(p.last_touch_skater):
			if p.last_touch_skater.home_team == offender.home_team and p.last_touch_skater.global_position.distance_to(p.global_position) < 2.8:
				offending_touched_puck = true
				break

	if offending_touched_puck:
		_enforce_penalty(offender, ref, duration)
	else:
		delayed_penalty_offender = offender
		delayed_penalty_ref = ref
		delayed_penalty_duration = duration
		if ref != null and is_instance_valid(ref):
			ref.set_delayed_penalty_signal(true)
		var g := get_team_goalie(not offender.home_team)
		if g != null and not g.pulled:
			g.pull()
			delayed_penalty_pulled_goalie = g
		Globals.play_sound_at("Blip2", offender.global_position, false)
		var off_team: String = StatBook.TEAMS[offender.get_team_index()]["name"]
		show_banner("DELAYED PENALTY on %s (%s)!" % [offender.get_skater_display(), off_team], Color(1.0, 0.78, 0.1), 2.5)


func on_puck_possessed(skater: Skater) -> void:
	if delayed_penalty_offender == null or not is_instance_valid(delayed_penalty_offender):
		delayed_penalty_offender = null
		return
	if anim_manager == null or anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return
	if fight_controller != null and fight_controller.active:
		return
	if skater != null and skater.home_team == delayed_penalty_offender.home_team:
		var offender := delayed_penalty_offender
		var ref := delayed_penalty_ref
		var dur := delayed_penalty_duration
		cancel_delayed_penalty()
		_enforce_penalty(offender, ref, dur)


func cancel_delayed_penalty() -> void:
	if delayed_penalty_ref != null and is_instance_valid(delayed_penalty_ref):
		delayed_penalty_ref.set_delayed_penalty_signal(false)
	if delayed_penalty_pulled_goalie != null and is_instance_valid(delayed_penalty_pulled_goalie) and delayed_penalty_pulled_goalie.pulled:
		delayed_penalty_pulled_goalie.return_to_net()
	delayed_penalty_offender = null
	delayed_penalty_ref = null
	delayed_penalty_pulled_goalie = null


func _enforce_penalty(offender: Skater, ref: Referee, duration: float) -> void:
	if offender == null or not is_instance_valid(offender):
		return
	if fight_controller != null and fight_controller.active:
		return
	if anim_manager != null and anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return
	offender.penalty(duration, false)
	Globals.play_sound_at("Blip1", offender.global_position, false)
	show_banner("PENALTY! %s — 0:%02d in the box" % [offender.get_skater_display(), int(duration)], Color(1.0, 0.35, 0.2), 2.5)
	if anim_manager != null:
		anim_manager.set_phase(AnimationManager.Phase.PRE_PENALTY_SKATE)
	if ref != null and is_instance_valid(ref):
		ref.anim_state = "skate_to"
		ref.target_pos = Vector3(0.0, 0.0, -2.5)


func _release_earliest_minor_penalty(penalized_home_team: bool) -> bool:
	var best: Skater = null
	var min_time: float = INF
	for s in get_tree().get_nodes_in_group("skaters"):
		if s is Skater and s.home_team == penalized_home_team and s.is_in_penalty() and not s.is_major_penalty and s.penalty_time > 0.0:
			if s.penalty_time < min_time:
				min_time = s.penalty_time
				best = s
	if best != null:
		best.release_from_penalty_early()
		return true
	return false


# --- Gloves-Off Fights ---

func try_start_fight(s1: Skater, s2: Skater, total_heat: float, was_grabbing: bool) -> bool:
	if is_practice or anim_manager == null or fight_controller == null:
		return false
	if s1 == null or s2 == null or s1 == s2 or not is_instance_valid(s1) or not is_instance_valid(s2):
		return false
	if anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return false
	if fight_controller.active or fight_cooldown > 0.0 or is_overtime_active() or shootout_active:
		return false
	if s1.is_out_of_play() or s2.is_out_of_play() or is_extra_attacker(s1) or is_extra_attacker(s2):
		return false

	var human_involved: bool = (s1.ghost != null or s2.ghost != null)
	var trigger: bool = false
	if was_grabbing and total_heat >= 50.0:
		trigger = true
	elif total_heat >= 85.0:
		trigger = true if human_involved else (randf() < 0.45)
	if not trigger:
		return false

	cancel_delayed_penalty()
	anim_manager.set_phase(AnimationManager.Phase.FIGHT)
	fight_controller.start_fight(s1, s2, self)
	if not fight_controller.active:
		anim_manager.set_phase(AnimationManager.Phase.PLAYING)
		return false
	return true


func try_start_ref_fight(skater: Skater, ref: Referee) -> bool:
	if is_practice or anim_manager == null or fight_controller == null:
		return false
	if skater == null or ref == null or not is_instance_valid(skater) or not is_instance_valid(ref):
		return false
	if anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return false
	if fight_controller.active or is_overtime_active() or shootout_active:
		return false
	if skater.is_out_of_play() or is_extra_attacker(skater) or randf() >= 0.01:
		return false

	cancel_delayed_penalty()
	anim_manager.set_phase(AnimationManager.Phase.FIGHT)
	fight_controller.start_fight(skater, ref, self)
	if not fight_controller.active:
		anim_manager.set_phase(AnimationManager.Phase.PLAYING)
		return false
	return true


# --- Overtime & Shootout ---

func is_overtime_active() -> bool:
	return current_period >= 4 and not shootout_active


func is_overtime_3v3() -> bool:
	return current_period >= 4 and ot_is_3v3 and not shootout_active


func is_shootout_active() -> bool:
	return shootout_active


func get_period_duration(period_num: int) -> float:
	if period_num >= 4 and ot_is_3v3:
		return clampf(Globals.period_length * 0.5, 45.0, 90.0)
	return Globals.period_length


func get_next_tiebreaker_action() -> String:
	if Season.is_playoff_match():
		return "start_playoff_ot"
	var effective_ot_mode: int = 2 if Season.season_on else Globals.ot_mode
	if effective_ot_mode == 0:
		return "finish_tie"
	if current_period == 3:
		return "start_3v3_ot"
	if effective_ot_mode == 2:
		return "start_shootout"
	return "finish_ot_tie"


func prepare_overtime(use_3v3: bool) -> void:
	ot_is_3v3 = use_3v3
	if use_3v3:
		for team_name in ["Team1", "Team2"]:
			var team_node := get_node_or_null(team_name)
			if team_node:
				var children := team_node.get_children()
				for i in range(children.size()):
					if children[i] is Skater:
						children[i].set_ot_benched(i >= 3)
		_ensure_players_on_active_skaters()
		show_banner("SUDDEN DEATH OVERTIME (3v3)!", Color(0.95, 0.3, 0.2), 3.5)
	else:
		show_banner("PLAYOFF SUDDEN DEATH OVERTIME!", Color(1.0, 0.8, 0.15), 3.5)


func _ensure_players_on_active_skaters() -> void:
	for p in get_active_players():
		if p.skater is Skater and p.skater.ot_benched:
			var team_node := get_node_or_null("Team1" if p.skater.home_team else "Team2")
			p.skater.ghost = null
			p.skater = null
			if team_node:
				for s in team_node.get_children():
					if s is Skater and not s.ot_benched and s.ghost == null:
						s.ghost = p
						p.skater = s
						break


func start_shootout() -> void:
	shootout_active = true
	shootout_round = 1
	shootout_turn_home = true
	shootout_home_goals = 0
	shootout_away_goals = 0
	shootout_home_results.clear()
	shootout_away_results.clear()
	shootout_home_idx = 0
	shootout_away_idx = 0
	last_scoring_puck = null
	cancel_delayed_penalty()

	# Shootout always uses a single puck even if regulation had 2 pucks
	var pucks := get_tree().get_nodes_in_group("pucks")
	for i in range(1, pucks.size()):
		var extra = pucks[i]
		if extra is Puck:
			extra.remove_from_group("pucks")
			extra.visible = false
			extra.freeze = true
			extra.colidable = false

	if is_shootout_only():
		_cam_initialized = false

	if anim_manager:
		anim_manager.set_phase(AnimationManager.Phase.SHOOTOUT_SETUP)


func setup_shootout_turn() -> void:
	for ref in get_tree().get_nodes_in_group("referees"):
		if ref.has_method("set_shootout_hidden"):
			ref.set_shootout_hidden(true)

	for child in get_children():
		if child is Goalie:
			if child.pulled:
				child.return_to_net()
			child.home()

	var team_node := get_node_or_null("Team1" if shootout_turn_home else "Team2")
	var chosen: Skater = null
	if team_node and team_node.get_child_count() > 0:
		var idx: int = (shootout_home_idx if shootout_turn_home else shootout_away_idx) % team_node.get_child_count()
		chosen = team_node.get_child(idx) as Skater
		if shootout_turn_home:
			shootout_home_idx += 1
		else:
			shootout_away_idx += 1

	shootout_shooter = chosen
	shootout_shot_clock = 12.0
	shootout_puck_released_timer = 0.0
	shootout_goalie_touched = false

	var start_x: float = -1.6 if shootout_turn_home else 1.6
	for s in get_tree().get_nodes_in_group("skaters"):
		if s is Skater:
			s.ghost = null
			if s == chosen:
				s.set_ot_benched(false)
				s.home()
				s.initial_position = Vector3(start_x, 0.0, 0.0)
				s.global_position = Vector3(start_x, 0.0, 0.0)
				s.facing_dir = Vector3(1.0, 0.0, 0.0) if s.home_team else Vector3(-1.0, 0.0, 0.0)
				s.anim_state = "lerping"
			else:
				s.set_ot_benched(true)

	var assigned_shooter: bool = false
	var def_goalie := get_team_goalie(not shootout_turn_home)
	if def_goalie:
		def_goalie.ghost = null
	for p in get_active_players():
		p.skater = null
		var idx: int = p.player_index
		var choice: int = Globals.player_teams[idx] if (idx >= 0 and idx < Globals.player_teams.size()) else 0
		var player_is_home: bool = (choice == 0)
		if player_is_home == shootout_turn_home and not assigned_shooter and chosen != null:
			chosen.ghost = p
			p.skater = chosen
			assigned_shooter = true
			cam_yaw = 0.0 if shootout_turn_home else PI
		elif player_is_home != shootout_turn_home and Globals.allow_goalie_control and def_goalie != null and def_goalie.ghost == null:
			def_goalie.ghost = p
			p.skater = def_goalie

	for p in get_tree().get_nodes_in_group("pucks"):
		if p is Puck:
			p.home(Vector3(0.0, 0.06, 0.0))
			p.visible = true
			p.freeze = true
			p.colidable = true

	_update_shootout_ui()
	if chosen != null:
		var tname: String = StatBook.TEAMS[chosen.get_team_index()]["name"]
		show_banner("SHOOTOUT RD %d: %s (%s)" % [shootout_round, chosen.get_skater_display(), tname], chosen.get_jersey_color(), 1.6)


func begin_shootout_attempt() -> void:
	if shootout_shooter != null and is_instance_valid(shootout_shooter):
		shootout_shooter.anim_state = ""
		shootout_shooter.needs_reset = false
	for p in get_tree().get_nodes_in_group("pucks"):
		if p is Puck:
			p.freeze = false
			p.colidable = true
	Globals.play_sound_at("Blip2", Vector3.ZERO, false)


func on_shootout_goalie_touch(goalie: Goalie) -> void:
	if anim_manager == null or anim_manager.current_phase != AnimationManager.Phase.SHOOTOUT_ACTIVE:
		return
	if shootout_shooter != null and goalie.home_team != shootout_shooter.home_team:
		shootout_goalie_touched = true


func on_shootout_goal(goal_name: String) -> void:
	if anim_manager == null or anim_manager.current_phase != AnimationManager.Phase.SHOOTOUT_ACTIVE:
		return
	var valid_goal: bool = (shootout_turn_home and goal_name == "AwayGoal") or (not shootout_turn_home and goal_name == "HomeGoal")
	conclude_shootout_attempt(valid_goal)


func step_shootout(delta: float) -> void:
	shootout_shot_clock -= delta
	if shootout_shot_clock <= 0.0:
		conclude_shootout_attempt(false)
		return
	var puck_node: Puck = null
	for p in get_tree().get_nodes_in_group("pucks"):
		if p is Puck:
			puck_node = p
			break
	if puck_node == null:
		return
	if shootout_goalie_touched:
		shootout_puck_released_timer += delta
		if shootout_puck_released_timer > 0.6:
			conclude_shootout_attempt(false)
			return
	if shootout_turn_home and puck_node.global_position.x > Globals.AWAY_GOAL_X + 0.6:
		conclude_shootout_attempt(false)
		return
	if not shootout_turn_home and puck_node.global_position.x < Globals.HOME_GOAL_X - 0.6:
		conclude_shootout_attempt(false)
		return


func _build_shootout_skater_info(skater: Skater) -> Dictionary:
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


func conclude_shootout_attempt(scored: bool) -> void:
	if anim_manager == null or anim_manager.current_phase != AnimationManager.Phase.SHOOTOUT_ACTIVE:
		return
	if scored:
		if shootout_turn_home:
			shootout_home_goals += 1
			shootout_home_results.append("O")
			Globals.play_sound_at("GoalHome", Vector3.ZERO, false)
		else:
			shootout_away_goals += 1
			shootout_away_results.append("O")
			Globals.play_sound_at("GoalAway", Vector3.ZERO, false)
		if shootout_shooter != null and is_instance_valid(shootout_shooter):
			shootout_shooter.celebrating = true
			shootout_shooter.anim_state = "skating_around"
			if is_shootout_only():
				var s_info: Dictionary = _build_shootout_skater_info(shootout_shooter)
				var p_label: String = str(s_info.get("player_label", ""))
				if p_label != "":
					Globals.scorer_stats[p_label] = int(Globals.scorer_stats.get(p_label, 0)) + 1
				Globals.record_skater_stat(
					shootout_shooter.get_team_index(),
					shootout_shooter.home_team,
					shootout_shooter.jersey_number,
					shootout_shooter.skater_name,
					"goals",
					1
				)
				Globals.record_goal({
					"team_home": shootout_turn_home,
					"team_index": shootout_shooter.get_team_index(),
					"scorer_info": s_info,
					"assist_info": {},
					"tag": "SHOOTOUT GOAL",
					"period": shootout_round,
					"period_label": "SO Rd %d" % shootout_round,
					"clock": "",
					"home_score": shootout_home_goals,
					"away_score": shootout_away_goals,
				})
		show_banner("SHOOTOUT GOAL!", Color(0.2, 0.9, 0.3), 2.0)
	else:
		if shootout_turn_home:
			shootout_home_results.append("X")
		else:
			shootout_away_results.append("X")
		if is_shootout_only() and shootout_goalie_touched:
			var def_goalie := get_team_goalie(not shootout_turn_home)
			if def_goalie != null:
				Globals.record_skater_stat(
					def_goalie.get_team_index(),
					def_goalie.home_team,
					def_goalie.jersey_number,
					def_goalie.skater_name,
					"saves",
					1
				)
		Globals.play_sound_at("Blip1", Vector3.ZERO, false)
		show_banner("SAVED!" if shootout_goalie_touched else "NO GOAL!", Color(0.95, 0.35, 0.25), 2.0)

	for p in get_tree().get_nodes_in_group("pucks"):
		if p is Puck:
			p.freeze = true
			p.colidable = false

	_update_shootout_ui()
	anim_manager.set_phase(AnimationManager.Phase.SHOOTOUT_RESULT)


func advance_shootout_turn() -> void:
	var h_taken: int = shootout_home_results.size()
	var a_taken: int = shootout_away_results.size()
	var clinched: bool = false
	if shootout_round <= 3:
		var h_rem: int = 3 - h_taken
		var a_rem: int = 3 - a_taken
		if shootout_home_goals > shootout_away_goals + a_rem:
			clinched = true
		elif shootout_away_goals > shootout_home_goals + h_rem:
			clinched = true
		elif h_taken == 3 and a_taken == 3 and shootout_home_goals != shootout_away_goals:
			clinched = true
	else:
		if h_taken == a_taken and shootout_home_goals != shootout_away_goals:
			clinched = true

	if clinched:
		if is_shootout_only():
			home_score = shootout_home_goals
			away_score = shootout_away_goals
			Globals.match_ended_in = "SO_ONLY"
		else:
			if shootout_home_goals > shootout_away_goals:
				home_score += 1
			else:
				away_score += 1
			Globals.match_ended_in = "SO"
		Globals.match_shootout_home = shootout_home_goals
		Globals.match_shootout_away = shootout_away_goals
		finish_match()
		return

	if shootout_turn_home:
		shootout_turn_home = false
	else:
		shootout_turn_home = true
		shootout_round += 1
	if anim_manager:
		anim_manager.set_phase(AnimationManager.Phase.SHOOTOUT_SETUP)


func _update_shootout_ui() -> void:
	if shootout_panel == null or shootout_label == null:
		return
	shootout_panel.visible = shootout_active
	if not shootout_active:
		return
	var h_name: String = StatBook.TEAMS[Globals.home_team_index]["name"]
	var a_name: String = StatBook.TEAMS[Globals.away_team_index]["name"]
	var h_marks: String = " ".join(shootout_home_results)
	var a_marks: String = " ".join(shootout_away_results)
	var total_slots: int = maxi(3, shootout_round)
	for _i in range(shootout_home_results.size(), total_slots):
		h_marks = (h_marks + " -").strip_edges()
	for _i in range(shootout_away_results.size(), total_slots):
		a_marks = (a_marks + " -").strip_edges()
	shootout_label.text = "SHOOTOUT — ROUND %d\n%s: %s (%d)   |   %s: %s (%d)" % [
		shootout_round, h_name, h_marks, shootout_home_goals, a_name, a_marks, shootout_away_goals
	]


func finish_match() -> void:
	stop_mites_intermission()
	cancel_delayed_penalty()
	Globals.match_home_score = home_score
	Globals.match_away_score = away_score
	get_tree().change_scene_to_file("res://menu/score_recap.tscn")


func start_mites_intermission() -> void:
	if mites_controller == null:
		return
	for s in get_tree().get_nodes_in_group("skaters"):
		if s is Skater and not s.is_in_penalty():
			s.visible = false
			if s.stick:
				s.stick.set_stick_active(false)
	for child in get_children():
		if child is Goalie:
			child.visible = false
	for ref in get_tree().get_nodes_in_group("referees"):
		ref.visible = false
	mites_controller.start_mites(self)


func stop_mites_intermission() -> void:
	if mites_controller != null:
		mites_controller.stop_mites()
	for s in get_tree().get_nodes_in_group("skaters"):
		if s is Skater and not s.ot_benched:
			s.visible = true
	for child in get_children():
		if child is Goalie and not child.pulled:
			child.visible = true
	for ref in get_tree().get_nodes_in_group("referees"):
		ref.visible = true


func _process(delta: float) -> void:
	if not is_practice:
		if fight_cooldown > 0.0 and anim_manager.current_phase == AnimationManager.Phase.PLAYING:
			fight_cooldown = maxf(0.0, fight_cooldown - delta)

		if anim_manager.current_phase == AnimationManager.Phase.PLAYING:
			if time_remaining > 0.0:
				time_remaining -= delta
				if time_remaining <= 0.0:
					time_remaining = 0.0
					anim_manager.on_period_end()
			_check_ai_late_goalie_pull()

		update_ui()

	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and toast_panel:
			toast_panel.visible = false

	_update_third_person_camera(delta)
	_update_offscreen_puck_indicator()


func _update_third_person_camera(delta: float) -> void:
	if main_camera == null:
		return

	var desired_pos: Vector3 = Vector3(0.0, 18.0, 24.0)
	var desired_look: Vector3 = Vector3(0.0, 0.8, 0.0)

	var pucks := get_tree().get_nodes_in_group("pucks")
	var primary_puck: Puck = pucks[0] as Puck if (pucks.size() > 0 and pucks[0] is Puck) else null
	if is_replay and last_scoring_puck != null and is_instance_valid(last_scoring_puck):
		primary_puck = last_scoring_puck
	var active_players := get_active_players()

	var use_overview: bool = false
	if is_replay:
		use_overview = true
	elif anim_manager != null and anim_manager.current_phase in [
		AnimationManager.Phase.PRE_GAME_SKATE,
		AnimationManager.Phase.POST_PERIOD_SKATE_OUT,
		AnimationManager.Phase.POST_PERIOD_WAIT,
		AnimationManager.Phase.INTERMISSION_MITES,
		AnimationManager.Phase.PRE_PERIOD_SKATE,
	]:
		use_overview = true

	if fight_controller != null and fight_controller.active:
		# Dramatic 3D fight camera!
		desired_look = fight_controller.center_pos + Vector3(0.0, 1.0, 0.0)
		desired_pos = desired_look + Vector3(0.0, 3.8, 7.6)
	elif use_overview:
		var focus := Vector3.ZERO
		if is_replay and primary_puck != null:
			focus = primary_puck.global_position * 0.75
		desired_look = Vector3(focus.x, 0.6, focus.z * 0.4)
		desired_pos = Vector3(focus.x * 0.55, 16.5, 22.5 + focus.z * 0.25)
	elif active_players.size() == 1 and active_players[0].skater != null and is_instance_valid(active_players[0].skater) and camera_mode != CameraMode.BROADCAST_3D:
		# True 3D Third-Person Camera behind the player's skater!
		var sk: Node3D = active_players[0].skater
		var sk_pos: Vector3 = sk.global_position
		var focus_puck: Puck = Globals.get_closest_active_puck(sk_pos)
		if focus_puck == null:
			focus_puck = primary_puck
		var attack_yaw: float = 0.0 if ("home_team" in sk and sk.home_team) else PI

		if not _cam_initialized:
			cam_yaw = attack_yaw
			_cam_initialized = true

		# Automatic gentle yaw guidance when NOT manually MMB-orbiting
		if not _cam_orbiting:
			if camera_mode == CameraMode.THIRD_PERSON_PUCK_LOCK and focus_puck != null:
				var to_p := Vector3(focus_puck.global_position.x - sk_pos.x, 0.0, focus_puck.global_position.z - sk_pos.z)
				if to_p.length() > 3.8:
					var puck_yaw: float = atan2(to_p.z, to_p.x)
					cam_yaw = lerp_angle(cam_yaw, puck_yaw, clampf(delta * 2.8, 0.0, 1.0))
				else:
					# Steady view toward attacking goal while handling puck up close!
					cam_yaw = lerp_angle(cam_yaw, attack_yaw, clampf(delta * 1.4, 0.0, 1.0))
			else:
				# THIRD_PERSON_FOLLOW: gently follows forward skating & subtly biases toward play/puck
				if sk is RigidBody3D:
					var vel_xz := Vector3(sk.linear_velocity.x, 0.0, sk.linear_velocity.z)
					var cam_fwd := Vector3(cos(cam_yaw), 0.0, sin(cam_yaw))
					if vel_xz.length() > 2.2 and vel_xz.normalized().dot(cam_fwd) > 0.15:
						var vel_yaw: float = atan2(vel_xz.z, vel_xz.x)
						cam_yaw = lerp_angle(cam_yaw, vel_yaw, clampf(delta * 1.35, 0.0, 1.0))

		var fwd := Vector3(cos(cam_yaw), 0.0, sin(cam_yaw))
		var horiz_dist: float = cos(cam_pitch) * cam_distance
		var height_off: float = sin(cam_pitch) * cam_distance + 1.35

		desired_pos = sk_pos - fwd * horiz_dist + Vector3(0.0, height_off, 0.0)
		# Keep camera slightly inside outer arena walls so stands never block view
		desired_pos.x = clampf(desired_pos.x, -Globals.RINK_HALF_LENGTH - 5.5, Globals.RINK_HALF_LENGTH + 5.5)
		desired_pos.z = clampf(desired_pos.z, -Globals.RINK_HALF_WIDTH - 5.5, Globals.RINK_HALF_WIDTH + 5.5)
		desired_pos.y = maxf(2.2, desired_pos.y)

		desired_look = sk_pos + fwd * 3.8 + Vector3(0.0, 0.85, 0.0)
		# Subtle look bias toward closest puck when it's moderately ahead
		if focus_puck != null:
			var to_p: Vector3 = focus_puck.global_position - sk_pos
			if to_p.length() < 20.0:
				desired_look = desired_look.lerp(focus_puck.global_position + Vector3(0.0, 0.4, 0.0), 0.22)
	else:
		# Broadcast 3D / multi-human local play camera
		var avg := Vector3.ZERO
		var count: int = 0
		for p in active_players:
			if p.skater != null and is_instance_valid(p.skater):
				avg += p.skater.global_position
				count += 1
		var puck_avg := Vector3.ZERO
		var puck_vis_count: int = 0
		for node in pucks:
			if node is Puck and node.visible:
				puck_avg += node.global_position
				puck_vis_count += 1
		if puck_vis_count > 0:
			avg += puck_avg / float(puck_vis_count)
			count += 1
		elif primary_puck != null:
			avg += primary_puck.global_position
			count += 1
		if count > 0:
			avg /= float(count)
		desired_look = Vector3(avg.x, 0.6, avg.z * 0.5)
		desired_pos = Vector3(avg.x * 0.72, 14.5, 19.5 + avg.z * 0.35)

	if not _cam_initialized:
		cam_current_pos = desired_pos
		cam_current_look = desired_look
		_cam_initialized = true
	else:
		var follow_rate: float = 8.5 if camera_mode != CameraMode.BROADCAST_3D else 5.5
		cam_current_pos = cam_current_pos.lerp(desired_pos, clampf(delta * follow_rate, 0.0, 1.0))
		cam_current_look = cam_current_look.lerp(desired_look, clampf(delta * (follow_rate + 2.5), 0.0, 1.0))

	var shake_off := Vector3.ZERO
	if cam_shake > 0.001:
		shake_off = Vector3(randf_range(-cam_shake, cam_shake), randf_range(-cam_shake, cam_shake), randf_range(-cam_shake, cam_shake))
		cam_shake = maxf(0.0, cam_shake - delta * 2.2)

	main_camera.global_position = cam_current_pos + shake_off
	if main_camera.global_position.distance_squared_to(cam_current_look) > 0.01:
		main_camera.look_at(cam_current_look, Vector3.UP)


func _ensure_puck_pointer_labels(needed: int) -> void:
	if ui_layer == null:
		return
	var colors: Array[Color] = [Color(1.0, 0.88, 0.25), Color(1.0, 0.62, 0.14)]
	while puck_pointer_labels.size() < needed:
		var idx: int = puck_pointer_labels.size()
		var lbl := Label.new()
		lbl.visible = false
		lbl.label_settings = LabelSettings.new()
		lbl.label_settings.font_size = 18
		lbl.label_settings.font_color = colors[idx % colors.size()]
		lbl.label_settings.outline_size = 4
		lbl.label_settings.outline_color = Color.BLACK
		ui_layer.add_child(lbl)
		puck_pointer_labels.append(lbl)


func _update_offscreen_puck_indicator() -> void:
	if main_camera == null or ui_layer == null:
		return
	var raw_pucks := get_tree().get_nodes_in_group("pucks")
	var tracked_pucks: Array[Puck] = []
	for node in raw_pucks:
		if node is Puck and node.visible:
			tracked_pucks.append(node as Puck)

	if is_practice and tracked_pucks.size() > 1:
		tracked_pucks = [tracked_pucks[0]]

	_ensure_puck_pointer_labels(tracked_pucks.size())
	for lbl in puck_pointer_labels:
		lbl.visible = false

	if tracked_pucks.is_empty():
		return

	var vp_rect: Rect2 = get_viewport().get_visible_rect()
	var inner := vp_rect.grow(-36.0)
	var center: Vector2 = vp_rect.size * 0.5
	var multi: bool = tracked_pucks.size() > 1

	for i in range(tracked_pucks.size()):
		var lbl: Label = puck_pointer_labels[i]
		var puck_pos: Vector3 = tracked_pucks[i].global_position
		var is_behind: bool = main_camera.is_position_behind(puck_pos)
		var screen_pos: Vector2 = main_camera.unproject_position(puck_pos)
		if not is_behind and inner.has_point(screen_pos):
			lbl.visible = false
			continue

		lbl.visible = true
		var dir: Vector2 = screen_pos - center
		if is_behind:
			dir = -dir
		if dir.length_squared() < 1.0:
			dir = Vector2.DOWN
		dir = dir.normalized()
		var clamped_x: float = clampf(center.x + dir.x * (vp_rect.size.x * 0.44), 38.0, vp_rect.size.x - 126.0)
		var clamped_y: float = clampf(center.y + dir.y * (vp_rect.size.y * 0.42), 82.0, vp_rect.size.y - 54.0)
		if multi and i > 0:
			clamped_y = clampf(clamped_y + 24.0, 82.0, vp_rect.size.y - 54.0)
		lbl.position = Vector2(clamped_x, clamped_y)
		var arrow: String = ">" if dir.x > 0.4 else ("<" if dir.x < -0.4 else ("v" if dir.y > 0.0 else "^"))
		lbl.text = ("[PUCK %d %s]" % [i + 1, arrow]) if multi else ("[PUCK %s]" % arrow)


# --- 3D Replay ---

func start_replay() -> void:
	is_replay = true
	replay_index = 0
	replay_skipped_devices.clear()
	if ui_layer and not replay_label:
		replay_label = Label.new()
		replay_label.text = "INSTANT REPLAY"
		replay_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		replay_label.label_settings = LabelSettings.new()
		replay_label.label_settings.outline_size = 6
		replay_label.label_settings.font_size = 54
		replay_label.label_settings.outline_color = Color.BLACK
		replay_label.label_settings.font_color = Color.RED
		replay_label.position = Vector2(0, 92)
		ui_layer.add_child(replay_label)
	if ui_layer and not replay_skip_margin:
		replay_skip_margin = MarginContainer.new()
		replay_skip_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		replay_skip_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		replay_skip_margin.add_theme_constant_override("margin_left", 24)
		replay_skip_margin.add_theme_constant_override("margin_top", 24)
		replay_skip_margin.add_theme_constant_override("margin_right", 24)
		replay_skip_margin.add_theme_constant_override("margin_bottom", 24)
		ui_layer.add_child(replay_skip_margin)

		replay_skip_container = HBoxContainer.new()
		replay_skip_container.size_flags_horizontal = Control.SIZE_SHRINK_END
		replay_skip_container.size_flags_vertical = Control.SIZE_SHRINK_END
		replay_skip_container.alignment = BoxContainer.ALIGNMENT_END
		replay_skip_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		replay_skip_container.add_theme_constant_override("separation", 12)
		replay_skip_margin.add_child(replay_skip_container)
	update_replay_skip_ui()


func mark_player_replay_skip(device_id: int) -> bool:
	if not is_replay:
		return false
	var found: bool = false
	for p in get_active_players():
		if p.device_id == device_id:
			found = true
			break
	if not found:
		return false
	if not replay_skipped_devices.get(device_id, false):
		replay_skipped_devices[device_id] = true
		update_replay_skip_ui()
	return are_all_players_skipping_replay()


func are_all_players_skipping_replay() -> bool:
	var active_players := get_active_players()
	if active_players.is_empty():
		return true
	for p in active_players:
		if not replay_skipped_devices.get(p.device_id, false):
			return false
	return true


func update_replay_skip_ui() -> void:
	if not replay_skip_container:
		return
	for child in replay_skip_container.get_children():
		replay_skip_container.remove_child(child)
		child.queue_free()
	for p in get_active_players():
		if replay_skipped_devices.get(p.device_id, false):
			continue
		var player_color: Color = Globals.player_colors[p.player_index] if (p.player_index >= 0 and p.player_index < Globals.player_colors.size()) else Color.WHITE
		var circle := Panel.new()
		circle.custom_minimum_size = Vector2(36, 36)
		circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = player_color
		style.set_corner_radius_all(18)
		style.border_color = Color.BLACK
		style.set_border_width_all(3)
		circle.add_theme_stylebox_override("panel", style)
		replay_skip_container.add_child(circle)


func stop_replay() -> void:
	is_replay = false
	replay_skipped_devices.clear()
	if replay_label:
		replay_label.queue_free()
		replay_label = null
	if replay_skip_margin:
		replay_skip_margin.queue_free()
		replay_skip_margin = null
		replay_skip_container = null


func _physics_process(_delta: float) -> void:
	if not is_replay:
		var frame_data: Dictionary = {}
		for s in get_tree().get_nodes_in_group("skaters") + get_tree().get_nodes_in_group("referees"):
			if s is Node3D:
				var entry := {
					"type": "skater",
					"pos": s.global_position,
					"yaw": s.visual_yaw if "visual_yaw" in s else 0.0,
					"visible": s.visible,
				}
				if s is Skater and s.stick:
					entry["stick_angle"] = s.stick.current_angle
					entry["stick_reach"] = s.stick.current_reach
					entry["stick_loft"] = s.stick.current_loft
					entry["stick_lift"] = s.stick.current_lift
				frame_data[s.get_instance_id()] = entry

		for child in get_children():
			if child is Goalie:
				frame_data[child.get_instance_id()] = {
					"type": "goalie",
					"pos": child.global_position,
					"visible": child.visible,
				}

		for p in get_tree().get_nodes_in_group("pucks"):
			if p is Puck:
				frame_data[p.get_instance_id()] = {
					"type": "puck",
					"pos": p.global_position,
					"rot": p.rotation,
					"visible": p.visible,
				}

		replay_buffer.append(frame_data)
		if replay_buffer.size() > 480:
			replay_buffer.pop_front()
	else:
		if replay_buffer.size() > 0:
			var frame_data: Dictionary = replay_buffer[replay_index]
			for id in frame_data:
				var node = instance_from_id(id)
				if node == null or not is_instance_valid(node):
					continue
				var data: Dictionary = frame_data[id]
				if data["type"] == "skater":
					node.global_position = data["pos"]
					node.visible = data["visible"]
					if "visual" in node and node.visual:
						node.visual.rotation.y = data["yaw"]
					if node is Skater and node.stick and data.has("stick_angle"):
						node.stick.current_angle = data["stick_angle"]
						node.stick.current_reach = data["stick_reach"]
						node.stick.current_loft = data["stick_loft"]
						node.stick.current_lift = float(data.get("stick_lift", 0.0))
						node.stick._update_visual_and_body(true)
						if node.visual:
							node.visual.set_stick_hand_targets(node.stick.stick_visible, node.stick.top_hand_world, node.stick.bottom_hand_world)
				elif data["type"] == "goalie":
					node.global_position = data["pos"]
					node.visible = data["visible"]
				elif data["type"] == "puck":
					node.global_position = data["pos"]
					node.rotation = data["rot"]
					node.visible = data["visible"]

			replay_index = (replay_index + 1) % replay_buffer.size()


# --- HUD Setup ---

func setup_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	score_label = Label.new()
	score_label.text = "0 - 0"
	score_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.label_settings = LabelSettings.new()
	score_label.label_settings.outline_size = 6
	score_label.label_settings.font_size = 56
	score_label.label_settings.outline_color = Color.BLACK
	ui_layer.add_child(score_label)

	period_label = Label.new()
	period_label.text = "Period 1"
	period_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	period_label.position = Vector2(20, 20)
	period_label.label_settings = LabelSettings.new()
	period_label.label_settings.outline_size = 5
	period_label.label_settings.font_size = 30
	period_label.label_settings.outline_color = Color.BLACK
	ui_layer.add_child(period_label)

	timer_label = Label.new()
	timer_label.text = "2:00"
	timer_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	timer_label.label_settings = period_label.label_settings
	timer_label.position = Vector2(-20, 20)
	timer_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ui_layer.add_child(timer_label)

	# Off-screen puck direction badges
	puck_pointer_labels.clear()
	_ensure_puck_pointer_labels(maxi(1, puck_count))
	puck_pointer_label = puck_pointer_labels[0]

	# Compact bottom-left controls hint
	hud_hint_label = Label.new()
	hud_hint_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hud_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud_hint_label.position = Vector2(18, -32)
	hud_hint_label.label_settings = LabelSettings.new()
	hud_hint_label.label_settings.font_size = 15
	hud_hint_label.label_settings.font_color = Color(0.88, 0.94, 1.0, 0.88)
	hud_hint_label.label_settings.outline_size = 3
	hud_hint_label.label_settings.outline_color = Color.BLACK
	ui_layer.add_child(hud_hint_label)
	_update_hud_hint()

	# Power Play / Delayed Penalty Pill
	pp_panel = PanelContainer.new()
	pp_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pp_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pp_panel.position = Vector2(0, 70)
	pp_panel.visible = false
	pp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pp_style := StyleBoxFlat.new()
	pp_style.bg_color = Color(0.1, 0.1, 0.14, 0.88)
	pp_style.border_color = Color(1.0, 0.8, 0.15)
	pp_style.set_border_width_all(2)
	pp_style.set_corner_radius_all(8)
	pp_style.content_margin_left = 16
	pp_style.content_margin_right = 16
	pp_style.content_margin_top = 4
	pp_style.content_margin_bottom = 4
	pp_panel.add_theme_stylebox_override("panel", pp_style)
	ui_layer.add_child(pp_panel)

	pp_label = Label.new()
	pp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pp_label.add_theme_font_size_override("font_size", 20)
	pp_panel.add_child(pp_label)

	# Shootout Scoreboard Panel
	shootout_panel = PanelContainer.new()
	shootout_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	shootout_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	shootout_panel.position = Vector2(0, 70)
	shootout_panel.visible = false
	shootout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var so_style := StyleBoxFlat.new()
	so_style.bg_color = Color(0.08, 0.10, 0.16, 0.9)
	so_style.border_color = Color(0.95, 0.85, 0.25)
	so_style.set_border_width_all(2)
	so_style.set_corner_radius_all(8)
	so_style.content_margin_left = 20
	so_style.content_margin_right = 20
	so_style.content_margin_top = 6
	so_style.content_margin_bottom = 6
	shootout_panel.add_theme_stylebox_override("panel", so_style)
	ui_layer.add_child(shootout_panel)

	shootout_label = Label.new()
	shootout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shootout_label.add_theme_font_size_override("font_size", 20)
	shootout_panel.add_child(shootout_label)

	# Event Toast Banner
	toast_panel = PanelContainer.new()
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_panel.position = Vector2(0, 118)
	toast_panel.visible = false
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_style := StyleBoxFlat.new()
	t_style.bg_color = Color(0.08, 0.09, 0.13, 0.9)
	t_style.border_color = Color.WHITE
	t_style.set_border_width_all(2)
	t_style.set_corner_radius_all(8)
	t_style.content_margin_left = 18
	t_style.content_margin_right = 18
	t_style.content_margin_top = 6
	t_style.content_margin_bottom = 6
	toast_panel.add_theme_stylebox_override("panel", t_style)
	ui_layer.add_child(toast_panel)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 22)
	toast_panel.add_child(toast_label)

	# Broadcast Goal Banner (Bottom Center)
	goal_banner_panel = PanelContainer.new()
	goal_banner_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	goal_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	goal_banner_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	goal_banner_panel.position = Vector2(0, -48)
	goal_banner_panel.visible = false
	goal_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gb_style := StyleBoxFlat.new()
	gb_style.bg_color = Color(0.07, 0.09, 0.14, 0.92)
	gb_style.border_color = Color(0.92, 0.92, 0.95)
	gb_style.set_border_width_all(3)
	gb_style.set_corner_radius_all(10)
	gb_style.content_margin_left = 16
	gb_style.content_margin_right = 24
	gb_style.content_margin_top = 10
	gb_style.content_margin_bottom = 10
	goal_banner_panel.add_theme_stylebox_override("panel", gb_style)
	ui_layer.add_child(goal_banner_panel)

	var gb_hbox := HBoxContainer.new()
	gb_hbox.add_theme_constant_override("separation", 14)
	goal_banner_panel.add_child(gb_hbox)

	goal_banner_accent = ColorRect.new()
	goal_banner_accent.custom_minimum_size = Vector2(12, 54)
	goal_banner_accent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	goal_banner_accent.color = Color.GOLD
	gb_hbox.add_child(goal_banner_accent)

	var gb_vbox := VBoxContainer.new()
	gb_vbox.add_theme_constant_override("separation", 2)
	gb_hbox.add_child(gb_vbox)

	goal_banner_title = Label.new()
	goal_banner_title.add_theme_font_size_override("font_size", 28)
	goal_banner_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.25))
	gb_vbox.add_child(goal_banner_title)

	goal_banner_sub = HBoxContainer.new()
	goal_banner_sub.add_theme_constant_override("separation", 0)
	goal_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gb_vbox.add_child(goal_banner_sub)


func _update_hud_hint() -> void:
	if hud_hint_label == null:
		return
	var cam_names := ["3rd-Person Follow", "Puck Lock", "Broadcast 3D"]
	var any_always: bool = false
	var any_offense: bool = false
	var any_off: bool = false
	for p in get_active_players():
		var mode: int = p.get_auto_stick_mode() if p.has_method("get_auto_stick_mode") else (Globals.AutoStickMode.ON_ALWAYS if (p.has_method("is_auto_stick_enabled") and p.is_auto_stick_enabled()) else Globals.AutoStickMode.OFF)
		if mode == Globals.AutoStickMode.ON_ALWAYS:
			any_always = true
		elif mode == Globals.AutoStickMode.ON_FOR_OFFENSE:
			any_offense = true
		else:
			any_off = true
	if any_always and not any_offense and not any_off:
		hud_hint_label.text = "WASD/L-Stick: Skate & Aim  |  Hold Shoot: Aim & Fire  |  Pass: Pass/Call  |  Check: Check  |  MMB: Orbit  |  C: %s" % cam_names[int(camera_mode)]
	elif any_offense and not any_always and not any_off:
		hud_hint_label.text = "WASD/L-Stick: Skate  |  Mouse/R-Stick: Manual Stick (Off-Puck)  |  With Puck: Hold Shoot / Pass  |  MMB: Orbit  |  C: %s" % cam_names[int(camera_mode)]
	else:
		hud_hint_label.text = "WASD/L-Stick: Skate  |  Mouse/R-Stick: Stick  |  LMB/LT: Lift Stick  |  RMB/Space/RT: Loft Blade  |  MMB: Orbit  |  C: %s" % cam_names[int(camera_mode)]


func show_banner(text: String, accent_color: Color = Color.GOLD, duration: float = 2.5) -> void:
	if toast_panel == null or toast_label == null:
		return
	toast_label.text = text
	var style: StyleBoxFlat = toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style:
		style.border_color = accent_color
	toast_panel.visible = true
	toast_timer = duration


func show_goal_banner(team_home: bool, scorer_info: Dictionary, assist_info: Dictionary, tag: String = "") -> void:
	if goal_banner_panel == null:
		return
	var team_idx: int = Globals.home_team_index if team_home else Globals.away_team_index
	var team_data: Dictionary = StatBook.TEAMS[team_idx]
	var team_name: String = str(team_data["name"])
	var team_col: Color = Globals.get_goal_team_color(team_idx, team_home)

	goal_banner_accent.color = team_col
	goal_banner_title.text = Globals.format_goal_title(team_name, tag)
	Globals.populate_goal_sub_row(goal_banner_sub, scorer_info, assist_info, 20, Color(0.95, 0.96, 1.0), 4)
	goal_banner_panel.visible = true


func hide_goal_banner() -> void:
	if goal_banner_panel != null:
		goal_banner_panel.visible = false


func _update_power_play_hud() -> void:
	if pp_panel == null or pp_label == null:
		return
	if shootout_active:
		pp_panel.visible = false
		return

	if delayed_penalty_offender != null and is_instance_valid(delayed_penalty_offender):
		var adv_team: String = StatBook.TEAMS[Globals.away_team_index if delayed_penalty_offender.home_team else Globals.home_team_index]["name"]
		var adv_home: bool = not delayed_penalty_offender.home_team
		var adv_skaters: int = 0
		var def_skaters: int = 0
		for s in get_tree().get_nodes_in_group("skaters"):
			if s is Skater and not s.ot_benched and not s.is_in_penalty():
				if s.home_team == adv_home:
					adv_skaters += 1
				else:
					def_skaters += 1
		if adv_skaters <= 0 or def_skaters <= 0:
			var limit: int = get_active_skater_limit()
			adv_skaters = limit + 1
			def_skaters = limit
		pp_label.text = "DELAYED PENALTY  |  %s %dv%d" % [adv_team, adv_skaters, def_skaters]
		var style: StyleBoxFlat = pp_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if style:
			style.border_color = Color(1.0, 0.8, 0.1)
		pp_panel.visible = true
		return

	var home_active: int = 0
	var away_active: int = 0
	var home_min_pen: float = INF
	var away_min_pen: float = INF
	var boost_team: int = -1
	var boost_max: float = 0.0

	for s in get_tree().get_nodes_in_group("skaters"):
		if not (s is Skater) or s.ot_benched:
			continue
		if s.is_in_penalty() and s.penalty_time > 0.0:
			if s.home_team:
				home_min_pen = minf(home_min_pen, s.penalty_time)
			else:
				away_min_pen = minf(away_min_pen, s.penalty_time)
		else:
			if s.home_team:
				home_active += 1
			else:
				away_active += 1
		if s.morale_boost_timer > boost_max:
			boost_max = s.morale_boost_timer
			boost_team = 0 if s.home_team else 1

	var style: StyleBoxFlat = pp_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if home_active > away_active and away_min_pen < INF:
		var secs: int = int(ceil(away_min_pen))
		var hname: String = StatBook.TEAMS[Globals.home_team_index]["name"]
		pp_label.text = "%s PP  %dv%d  0:%02d" % [hname, home_active, away_active, secs]
		if style:
			style.border_color = Globals.home_color
		pp_panel.visible = true
	elif away_active > home_active and home_min_pen < INF:
		var secs: int = int(ceil(home_min_pen))
		var aname: String = StatBook.TEAMS[Globals.away_team_index]["name"]
		pp_label.text = "%s PP  %dv%d  0:%02d" % [aname, away_active, home_active, secs]
		if style:
			style.border_color = Globals.away_color
		pp_panel.visible = true
	elif home_min_pen < INF and away_min_pen < INF:
		var secs: int = int(ceil(minf(home_min_pen, away_min_pen)))
		pp_label.text = "%dv%d  0:%02d" % [home_active, away_active, secs]
		if style:
			style.border_color = Color(0.85, 0.85, 0.9)
		pp_panel.visible = true
	elif boost_max > 0.0 and boost_team != -1:
		var bname: String = StatBook.TEAMS[Globals.home_team_index if boost_team == 0 else Globals.away_team_index]["name"]
		pp_label.text = "MOMENTUM BOOST: %s  0:%02d" % [bname, int(ceil(boost_max))]
		if style:
			style.border_color = Color(1.0, 0.85, 0.2)
		pp_panel.visible = true
	else:
		pp_panel.visible = false


func _get_hud_mode_suffix() -> String:
	match match_mode:
		Globals.MatchMode.MODE_4V4:
			return " (4v4)"
		Globals.MatchMode.MODE_3V3:
			return " (3v3)"
		Globals.MatchMode.MODE_5V5_2_PUCKS:
			return " (2 Pucks)"
		_:
			return ""


func update_ui() -> void:
	if score_label == null:
		return
	if is_shootout_only():
		score_label.text = "%d - %d" % [shootout_home_goals, shootout_away_goals]
	else:
		score_label.text = "%d - %d" % [home_score, away_score]
	if shootout_active:
		period_label.text = "SHOOTOUT"
		timer_label.text = "0:%02d" % maxi(0, int(ceil(shootout_shot_clock)))
	elif anim_manager != null and anim_manager.current_phase == AnimationManager.Phase.INTERMISSION_MITES:
		period_label.text = "1st Intermission"
		timer_label.text = "MITES"
	elif current_period == 4:
		var ot_tag: String = "3v3" if ot_is_3v3 else ""
		if puck_count > 1:
			ot_tag = (ot_tag + ", 2 Pucks") if ot_tag != "" else "2 Pucks"
		period_label.text = ("OT (%s)" % ot_tag) if ot_tag != "" else "OT"
		timer_label.text = "%d:%02d" % [int(time_remaining / 60.0), int(time_remaining) % 60]
	elif current_period > 4:
		period_label.text = "OT %d" % (current_period - 3)
		timer_label.text = "%d:%02d" % [int(time_remaining / 60.0), int(time_remaining) % 60]
	else:
		period_label.text = "Period %d%s" % [current_period, _get_hud_mode_suffix()]
		timer_label.text = "%d:%02d" % [int(time_remaining / 60.0), int(time_remaining) % 60]
	_update_power_play_hud()


func goal_scored(goal_name: String, scorer: String = "", assister: String = "", scorer_info: Dictionary = {}, assist_info: Dictionary = {}) -> void:
	if anim_manager != null and anim_manager.current_phase != AnimationManager.Phase.PLAYING:
		return
	var scoring_team_is_home: bool = (goal_name == "AwayGoal")
	if goal_name == "HomeGoal":
		away_score += 1
		Globals.play_sound_at("GoalAway", Vector3.ZERO, false)
	elif goal_name == "AwayGoal":
		home_score += 1
		Globals.play_sound_at("GoalHome", Vector3.ZERO, false)

	# Crowd jumps up and cheers!
	var crowd := get_node_or_null("Crowd3D")
	if crowd:
		for f in crowd.get_children():
			if f is Fan and not f.missing:
				f.stand(220)

	var banner_tag: String = ""
	if delayed_penalty_offender != null and is_instance_valid(delayed_penalty_offender):
		if delayed_penalty_offender.home_team != scoring_team_is_home:
			banner_tag = "DELAYED PENALTY GOAL!"
		cancel_delayed_penalty()

	var score_active: int = 0
	var def_active: int = 0
	for s in get_tree().get_nodes_in_group("skaters"):
		if s is Skater and not s.ot_benched and not s.is_in_penalty():
			if s.home_team == scoring_team_is_home:
				score_active += 1
			else:
				def_active += 1
	if score_active > def_active:
		if _release_earliest_minor_penalty(not scoring_team_is_home):
			banner_tag = "POWER PLAY GOAL!"

	if is_overtime_active():
		banner_tag = "OVERTIME WINNER!"

	if scorer != "":
		Globals.scorer_stats[scorer] = int(Globals.scorer_stats.get(scorer, 0)) + 1
	if not scorer_info.is_empty():
		Globals.record_skater_stat(
			int(scorer_info.get("team_index", -1)),
			bool(scorer_info.get("home_team", scoring_team_is_home)),
			int(scorer_info.get("number", 0)),
			str(scorer_info.get("name", "")),
			"goals",
			1
		)
	if assister != "":
		Globals.assist_stats[assister] = int(Globals.assist_stats.get(assister, 0)) + 1
	if not assist_info.is_empty():
		Globals.record_skater_stat(
			int(assist_info.get("team_index", -1)),
			bool(assist_info.get("home_team", scoring_team_is_home)),
			int(assist_info.get("number", 0)),
			str(assist_info.get("name", "")),
			"assists",
			1
		)

	var period_str: String = "P%d" % current_period
	if current_period == 4:
		period_str = "OT"
	elif current_period > 4:
		period_str = "OT%d" % (current_period - 3)
	var clock_str: String = "%d:%02d" % [int(time_remaining / 60.0), int(time_remaining) % 60]
	Globals.record_goal({
		"team_home": scoring_team_is_home,
		"team_index": Globals.home_team_index if scoring_team_is_home else Globals.away_team_index,
		"scorer_info": scorer_info.duplicate(true),
		"assist_info": assist_info.duplicate(true),
		"tag": banner_tag,
		"period": current_period,
		"period_label": period_str,
		"clock": clock_str,
		"home_score": home_score,
		"away_score": away_score,
	})
	show_goal_banner(scoring_team_is_home, scorer_info, assist_info, banner_tag)
