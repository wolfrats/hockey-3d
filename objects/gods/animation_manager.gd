class_name AnimationManager
extends Node

enum Phase {
	PRE_GAME_SKATE,
	PRE_GAME_LERP,
	PLAYING,
	POST_GOAL_SKATE,
	POST_GOAL_LERP,
	POST_PERIOD_SKATE_OUT,
	POST_PERIOD_WAIT,
	PRE_PERIOD_SKATE,
	PRE_PERIOD_LERP,
	PRE_PENALTY_SKATE,
	PRE_PENALTY_LERP,
	FACE_OFF,
	REPLAY,
	FIGHT,
	INTERMISSION_MITES,
	SHOOTOUT_SETUP,
	SHOOTOUT_ACTIVE,
	SHOOTOUT_RESULT
}

var current_phase: Phase = Phase.PRE_GAME_SKATE
var phase_timer: float = 0.0
var manager: Manager = null
var scoring_team_home: bool = false
var _puck_dropped_for_faceoff: bool = false


func _ready() -> void:
	manager = get_parent() as Manager
	if manager != null and manager.is_shootout_only():
		manager.start_shootout()
	else:
		set_phase(Phase.PRE_GAME_SKATE)


func _unhandled_input(event: InputEvent) -> void:
	if current_phase == Phase.INTERMISSION_MITES:
		if phase_timer > 0.0:
			return
		var press_start: bool = (event is InputEventKey and event.pressed and not event.is_echo() and (event.keycode == KEY_SPACE or event.physical_keycode == KEY_SPACE or event.keycode == KEY_ENTER)) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or event.is_action_pressed("shoot")
		var press_joy: bool = (event is InputEventJoypadButton and event.pressed and not event.is_echo() and (event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_X))
		if press_start or press_joy:
			if manager and manager.has_method("stop_mites_intermission"):
				manager.stop_mites_intermission()
			get_viewport().set_input_as_handled()
			set_phase(Phase.PRE_PERIOD_LERP)
		return

	if current_phase != Phase.REPLAY or not manager:
		return
	if event.is_action_pressed("ui_cancel"):
		return

	var skip_device_id: int = -1
	if event is InputEventJoypadButton and event.pressed and not event.is_echo():
		skip_device_id = event.device
	elif event is InputEventJoypadMotion and (event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT) and event.axis_value > 0.55:
		skip_device_id = event.device
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		skip_device_id = Globals.DEVICE_KEYBOARD_1
	elif not (event is InputEventJoypadButton) and not (event is InputEventJoypadMotion):
		if Globals.player_devices.has(Globals.DEVICE_KEYBOARD_2) and Globals.is_keyboard_action_event(Globals.DEVICE_KEYBOARD_2, event):
			skip_device_id = Globals.DEVICE_KEYBOARD_2
		elif event.is_action_pressed("ui_accept") or event.is_action_pressed("pass") \
				or event.is_action_pressed("shoot") or event.is_action_pressed("swap") \
				or event.is_action_pressed("check") or event.is_action_pressed("grab") \
				or event.is_action_pressed("sprint"):
			skip_device_id = Globals.DEVICE_KEYBOARD_1

	if skip_device_id != -1 and manager.has_method("mark_player_replay_skip"):
		var all_skipped: bool = manager.mark_player_replay_skip(skip_device_id)
		get_viewport().set_input_as_handled()
		if all_skipped:
			_finish_replay()


func _finish_replay() -> void:
	if manager and manager.has_method("stop_replay"):
		manager.stop_replay()
	if manager and manager.has_method("hide_goal_banner"):
		manager.hide_goal_banner()
	if manager and manager.has_method("is_overtime_active") and manager.is_overtime_active() and manager.home_score != manager.away_score:
		Globals.match_ended_in = "OT"
		manager.finish_match()
		return
	set_phase(Phase.FACE_OFF)


func _any_start_pressed() -> bool:
	if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("pass") \
			or Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("swap") \
			or Input.is_action_just_pressed("check") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return true
	for device in Globals.player_devices:
		if device >= 0 and Globals.is_joy_any_action_pressed(device):
			return true
		elif device == Globals.DEVICE_KEYBOARD_2:
			var kb2: Dictionary = Globals.get_keyboard_bindings(device)
			for act in Globals.GAMEPAD_ACTIONS:
				var kc: int = int(kb2.get(act, 0))
				if kc > 0 and Input.is_physical_key_pressed(kc as Key):
					return true
	return false


func _process(delta: float) -> void:
	if current_phase == Phase.PLAYING or current_phase == Phase.FIGHT:
		return

	if current_phase == Phase.SHOOTOUT_ACTIVE:
		if manager and manager.has_method("step_shootout"):
			manager.step_shootout(delta)
		return

	phase_timer -= delta

	match current_phase:
		Phase.PRE_GAME_SKATE:
			var rb: RinkBuilder3D = manager.get_rink_builder() if manager else null
			if rb and rb.lights_node:
				var spots := rb.lights_node.get_children()
				for i in range(mini(3, spots.size())):
					var spot := spots[i] as SpotLight3D
					if spot == null:
						continue
					var idx: float = float(i + 1)
					var t: float = float(Globals.ticks) / (65.0 - idx * 8.0)
					var lx: float = cos(t + idx * 2.1) * 16.0
					var lz: float = sin(t * 1.4 + idx) * 8.5
					spot.global_position = Vector3(lx, 11.0, lz)
			if _any_start_pressed():
				set_phase(Phase.PRE_GAME_LERP)
				if rb:
					rb.set_pregame_darkness(false)

		Phase.PRE_GAME_LERP:
			if phase_timer <= 0.0:
				set_phase(Phase.FACE_OFF)

		Phase.POST_GOAL_SKATE:
			if phase_timer <= 0.0:
				set_phase(Phase.POST_GOAL_LERP)

		Phase.POST_GOAL_LERP:
			if phase_timer <= 0.0:
				set_phase(Phase.REPLAY)

		Phase.REPLAY:
			if manager and manager.are_all_players_skipping_replay():
				_finish_replay()

		Phase.POST_PERIOD_SKATE_OUT:
			if phase_timer <= 0.0:
				set_phase(Phase.POST_PERIOD_WAIT)

		Phase.POST_PERIOD_WAIT:
			if phase_timer <= 0.0:
				if manager.current_period >= 3:
					if manager.home_score != manager.away_score:
						manager.finish_match()
					else:
						var action: String = manager.get_next_tiebreaker_action()
						if action == "start_playoff_ot":
							manager.prepare_overtime(false)
							set_phase(Phase.PRE_PERIOD_SKATE)
						elif action == "start_3v3_ot":
							manager.prepare_overtime(true)
							set_phase(Phase.PRE_PERIOD_SKATE)
						elif action == "start_shootout":
							manager.start_shootout()
						else:
							manager.finish_match()
				elif manager.current_period == 1:
					set_phase(Phase.INTERMISSION_MITES)
				else:
					set_phase(Phase.PRE_PERIOD_SKATE)

		Phase.INTERMISSION_MITES:
			pass

		Phase.PRE_PERIOD_SKATE:
			if _any_start_pressed() or phase_timer <= 0.0:
				set_phase(Phase.PRE_PERIOD_LERP)

		Phase.PRE_PERIOD_LERP:
			if phase_timer <= 0.0:
				manager.current_period += 1
				manager.time_remaining = manager.get_period_duration(manager.current_period)
				set_phase(Phase.FACE_OFF)

		Phase.PRE_PENALTY_SKATE:
			if phase_timer <= 0.0:
				set_phase(Phase.PRE_PENALTY_LERP)

		Phase.PRE_PENALTY_LERP:
			if phase_timer <= 0.0:
				set_phase(Phase.FACE_OFF)

		Phase.FACE_OFF:
			if phase_timer <= 0.8 and phase_timer + delta > 0.8:
				for ref in get_tree().get_nodes_in_group("referees"):
					if ref.has_method("shake"):
						ref.shake()

			if phase_timer <= 0.0 and not _puck_dropped_for_faceoff:
				_puck_dropped_for_faceoff = true
				# Physical 3D puck drop from mid-air onto the faceoff dot!
				for p in get_tree().get_nodes_in_group("pucks"):
					if p is Puck:
						p.freeze = false
						p.colidable = true
						p.linear_velocity = Vector3(0.0, -2.5, 0.0)
				Globals.play_sound_at("Blip2", Vector3.ZERO, false)
			elif _puck_dropped_for_faceoff and phase_timer <= -1.8:
				# Fallback to live play if nobody hits the puck after 1.8s
				set_phase(Phase.PLAYING)

		Phase.SHOOTOUT_SETUP:
			if phase_timer <= 0.0:
				set_phase(Phase.SHOOTOUT_ACTIVE)

		Phase.SHOOTOUT_RESULT:
			if phase_timer <= 0.0:
				if manager:
					manager.advance_shootout_turn()


func _set_boards_disabled(disabled: bool) -> void:
	if manager:
		var rb := manager.get_rink_builder()
		if rb:
			rb.set_boards_disabled(disabled)


func set_phase(new_phase: Phase) -> void:
	current_phase = new_phase
	_puck_dropped_for_faceoff = false

	var skaters := get_tree().get_nodes_in_group("skaters")
	var pucks := get_tree().get_nodes_in_group("pucks")

	if new_phase != Phase.POST_GOAL_SKATE and new_phase != Phase.POST_GOAL_LERP and new_phase != Phase.SHOOTOUT_RESULT:
		for s in skaters:
			if "celebrating" in s:
				s.celebrating = false

	match current_phase:
		Phase.PRE_GAME_SKATE:
			phase_timer = 999.0
			var rb := manager.get_rink_builder() if manager else null
			if rb:
				rb.set_pregame_darkness(true)
			if manager:
				var mode_prefix: String = ""
				if manager.match_mode != Globals.MatchMode.MODE_5V5:
					mode_prefix = Globals.get_match_mode_name(manager.match_mode).to_upper() + " "
				manager.show_banner("%sWARMUPS — Click or Press SPACE to Start!" % mode_prefix, Color(0.45, 0.88, 1.0), 8.0)
			var circle: bool = true
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "skating_circle" if circle else "skating_figure8"
					circle = not circle
			for p in pucks:
				p.visible = false
				p.freeze = true
				p.colidable = false

		Phase.PRE_GAME_LERP:
			phase_timer = 1.4
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "lerping"

		Phase.REPLAY:
			if manager:
				manager.start_replay()

		Phase.PLAYING:
			_set_boards_disabled(false)
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = ""
					s.initial_position = s.base_initial_position
			for ref in get_tree().get_nodes_in_group("referees"):
				ref.anim_state = ""
			for p in pucks:
				p.visible = true
				p.freeze = false
				p.colidable = true

		Phase.FACE_OFF:
			phase_timer = randf_range(2.2, 3.6)
			_set_boards_disabled(false)
			if manager:
				for child in manager.get_children():
					if child is Goalie and child.pulled:
						child.return_to_net()
					elif child is Goalie:
						child.home()

			skaters = get_tree().get_nodes_in_group("skaters")
			var team_has_penalty: bool = false
			for s in skaters:
				if s is Skater:
					if s.is_in_penalty() and s.penalty_time <= 0.0:
						s.finish_expired_penalty()
					if s.is_in_penalty():
						team_has_penalty = true
						continue
					if s.ot_benched:
						continue
					s.anim_state = "face_off"
					s.release_grab()
					s.sprinting = false
					s.checking = 0
					s.knocked_over = 0
					s.was_knocked_over = false

			var faceoff_pos := Vector3(0.0, 0.0, 0.0)
			if team_has_penalty:
				var home_pen: int = 0
				var away_pen: int = 0
				for s in skaters:
					if s is Skater and s.is_in_penalty() and s.penalty_time > 0.0:
						if s.home_team:
							home_pen += 1
						else:
							away_pen += 1
				if home_pen != away_pen:
					if home_pen > away_pen:
						faceoff_pos = Vector3(-Globals.FACEOFF_ZONE_X, 0.0, -Globals.FACEOFF_ZONE_Z)
					else:
						faceoff_pos = Vector3(Globals.FACEOFF_ZONE_X, 0.0, Globals.FACEOFF_ZONE_Z)

			# Hold puck(s) slightly above the ice ready for the ref's physical drop!
			var live_pucks: Array[Puck] = []
			for p in pucks:
				if p is Puck:
					live_pucks.append(p as Puck)
			for pi in range(live_pucks.size()):
				var p: Puck = live_pucks[pi]
				var z_off: float = 0.0
				if live_pucks.size() > 1:
					z_off = (float(pi) - float(live_pucks.size() - 1) * 0.5) * 0.90
				p.home(faceoff_pos + Vector3(0.0, 0.95, z_off))
				p.visible = true
				p.freeze = true
				p.colidable = true

			for ref in get_tree().get_nodes_in_group("referees"):
				ref.anim_state = "skate_to"
				ref.target_pos = faceoff_pos + Vector3(0.0, 0.0, -2.2)

			var home_skaters: Array = []
			var away_skaters: Array = []
			for s in skaters:
				if s is Skater and s.anim_state == "face_off" and not s.ot_benched:
					if s.home_team:
						home_skaters.append(s)
					else:
						away_skaters.append(s)

			var radius: float = 4.5
			for i in range(home_skaters.size()):
				var s: Skater = home_skaters[i]
				if i == 0:
					s.initial_position = faceoff_pos + Vector3(-1.55, 0.0, 0.0)
				else:
					var num_arc: int = maxi(1, home_skaters.size() - 1)
					var ang: float = PI if num_arc == 1 else (PI * 0.5 + PI * (float(i - 1) / float(num_arc - 1)))
					s.initial_position = faceoff_pos + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
				if s.statbook:
					s.health = s.statbook.max_health
				s.needs_reset = false

			for i in range(away_skaters.size()):
				var s: Skater = away_skaters[i]
				if i == 0:
					s.initial_position = faceoff_pos + Vector3(1.55, 0.0, 0.0)
				else:
					var num_arc: int = maxi(1, away_skaters.size() - 1)
					var ang: float = 0.0 if num_arc == 1 else (-PI * 0.5 + PI * (float(i - 1) / float(num_arc - 1)))
					s.initial_position = faceoff_pos + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
				if s.statbook:
					s.health = s.statbook.max_health
				s.needs_reset = false

			if manager:
				manager.show_banner("FACE-OFF! Swing your stick on the puck drop!", Color(0.95, 0.90, 0.3), 2.0)

		Phase.POST_GOAL_SKATE:
			phase_timer = 2.0
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "skating_around"
					s.celebrating = (s.home_team == scoring_team_home)
					s.sprinting = false
					s.release_grab()

		Phase.POST_GOAL_LERP:
			phase_timer = 1.4
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "lerping"
					s.celebrating = (s.home_team == scoring_team_home)
			for p in pucks:
				p.visible = false
				p.freeze = true
				p.colidable = false

		Phase.POST_PERIOD_SKATE_OUT:
			phase_timer = 2.2
			if manager:
				manager.cancel_delayed_penalty()
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "skating_out"
			_set_boards_disabled(true)
			for p in pucks:
				p.visible = false
				p.freeze = true
				p.colidable = false

		Phase.POST_PERIOD_WAIT:
			phase_timer = 2.0

		Phase.PRE_PERIOD_SKATE:
			phase_timer = 3.5
			var circle: bool = true
			for s in skaters:
				if s is Skater:
					if s.is_in_penalty() and s.penalty_time <= 0.0:
						s.finish_expired_penalty()
					if s.is_out_of_play():
						continue
					s.anim_state = "skating_circle" if circle else "skating_figure8"
					circle = not circle

		Phase.PRE_PERIOD_LERP:
			phase_timer = 1.4
			for s in skaters:
				if s is Skater:
					if s.is_in_penalty() and s.penalty_time <= 0.0:
						s.finish_expired_penalty()
					if s.is_out_of_play():
						continue
					s.visible = true
					s.anim_state = "lerping"

		Phase.PRE_PENALTY_SKATE:
			phase_timer = 1.6
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "skating_around"
			for p in pucks:
				p.visible = false
				p.freeze = true
				p.colidable = false

		Phase.PRE_PENALTY_LERP:
			phase_timer = 1.1
			for s in skaters:
				if s is Skater and not s.is_out_of_play():
					s.anim_state = "lerping"
			for p in pucks:
				p.visible = false
				p.freeze = true
				p.colidable = false

		Phase.FIGHT:
			phase_timer = 0.0

		Phase.INTERMISSION_MITES:
			phase_timer = 0.5
			if manager:
				manager.start_mites_intermission()

		Phase.SHOOTOUT_SETUP:
			phase_timer = 1.6
			_set_boards_disabled(false)
			if manager:
				manager.setup_shootout_turn()

		Phase.SHOOTOUT_ACTIVE:
			phase_timer = 0.0
			if manager:
				manager.begin_shootout_attempt()

		Phase.SHOOTOUT_RESULT:
			phase_timer = 2.0


func on_goal_scored(home_team_scored: bool = true) -> void:
	if current_phase == Phase.PLAYING:
		scoring_team_home = home_team_scored
		set_phase(Phase.POST_GOAL_SKATE)


func on_period_end() -> void:
	if current_phase == Phase.PLAYING:
		set_phase(Phase.POST_PERIOD_SKATE_OUT)
