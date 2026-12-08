extends Ghost

var skater: Skater = null
var puck: Puck = null

static var team_strategies: Dictionary = {}
static var next_strategy_switch: Dictionary = {}

var current_random_spot: Vector3 = Vector3.ZERO
var going_for_puck: bool = false
var going_for_puck_timer: float = 0.0
var anger: float = 0.0
var max_anger: float = 100.0
var is_angry: bool = false
var last_health: float = 0.0

# 3D physical stick swing state machine (AI plays by the exact same physics rules!)
var swing_state: String = "idle" # "idle", "windup", "followthrough", "cooldown"
var swing_timer: float = 0.0
var swing_windup_angle: float = 0.0
var swing_follow_angle: float = 0.0
var swing_loft: float = 0.0
var faceoff_react_timer: float = -1.0


func _ready() -> void:
	pass


func _physics_process(_delta: float) -> void:
	if skater != null and is_instance_valid(skater):
		global_position = skater.global_position


func is_delegated_chaser() -> bool:
	if puck == null or skater == null:
		return false
	var nodes := skater.get_tree().get_nodes_in_group("skaters")
	var closest_teammate: Skater = null
	var min_dist: float = INF
	var allow_all: bool = Globals.manager != null and (Globals.manager.get_active_skater_limit() <= 4 or Globals.manager.puck_count > 1)
	for node in nodes:
		if node is Skater and node.home_team == skater.home_team and not node.is_out_of_play():
			var idx: int = node.get_index()
			if allow_all or idx in [1, 2, 3]:
				var d: float = node.global_position.distance_squared_to(puck.global_position)
				if d < min_dist:
					min_dist = d
					closest_teammate = node
	return closest_teammate == skater


func get_most_forward_teammate() -> Skater:
	var nodes := skater.get_tree().get_nodes_in_group("skaters")
	var best: Skater = null
	var max_fwd: float = -INF
	var fwd_sign: float = 1.0 if skater.home_team else -1.0
	for node in nodes:
		if node is Skater and node.home_team == skater.home_team and node != skater and not node.is_out_of_play():
			var score: float = node.global_position.x * fwd_sign
			if score > max_fwd:
				max_fwd = score
				best = node
	return best


func get_opponent_skater_to_ram() -> Skater:
	var nodes := skater.get_tree().get_nodes_in_group("skaters")
	var opponents: Array[Skater] = []
	for node in nodes:
		if node is Skater and node.home_team != skater.home_team and not node.is_out_of_play():
			opponents.append(node)
	if opponents.size() > 0:
		return opponents[skater.get_index() % opponents.size()]
	return null


func get_preferred_spot(attack: bool, index: int, attack_x: float, defend_x: float, forward_dir: float) -> Vector3:
	var base_x: float = attack_x if attack else defend_x
	var dir: float = -forward_dir if attack else forward_dir
	match index:
		0:
			return Vector3(base_x + dir * 6.5, 0.0, 0.0)
		1:
			return Vector3(base_x + dir * 9.5, 0.0, -5.2)
		2:
			return Vector3(base_x + dir * 9.5, 0.0, 5.2)
		3:
			if Globals.manager != null and Globals.manager.get_active_skater_limit() == 4:
				return Vector3(base_x + dir * 13.5, 0.0, 0.0)
			return Vector3(base_x + dir * 13.5, 0.0, -7.8)
		4:
			return Vector3(base_x + dir * 13.5, 0.0, 7.8)
		_:
			return Vector3(base_x + dir * 6.5, 0.0, 0.0)


func handle_faceoff_stick(delta: float, cur_skater: Skater, puck_node: Puck) -> void:
	self.skater = cur_skater
	var to_p: Vector3 = puck_node.global_position - cur_skater.global_position
	to_p.y = 0.0
	var p_ang: float = atan2(to_p.z, to_p.x)
	var draw_side: float = 1.0 if cur_skater.home_team else -1.0

	if puck_node.freeze:
		# Ready stance slightly to the side of the puck
		faceoff_react_timer = -1.0
		cur_skater.set_stick_control(wrapf(p_ang + 0.55 * draw_side, -PI, PI), 1.35, 0.0)
		return

	if faceoff_react_timer < 0.0:
		var diff: int = Globals.home_ai_difficulty if cur_skater.home_team else Globals.away_ai_difficulty
		faceoff_react_timer = randf_range(0.06, 0.24) * (1.0 - float(diff) * 0.22)
	faceoff_react_timer -= delta
	if faceoff_react_timer <= 0.0:
		# Physically whip stick backward across the puck to draw it to teammates!
		var back_ang: float = wrapf(p_ang - 1.15 * draw_side, -PI, PI)
		cur_skater.set_stick_control(back_ang, 1.55, 0.0)


func _start_physical_swing(cur_skater: Skater, puck_pos: Vector3, aim_dir: Vector3, loft: float, windup_time: float = 0.20) -> void:
	var to_puck: Vector3 = puck_pos - cur_skater.global_position
	to_puck.y = 0.0
	var puck_ang: float = atan2(to_puck.z, to_puck.x)
	var aim_xz := Vector2(aim_dir.x, aim_dir.z).normalized()
	var radial_xz := Vector2(cos(puck_ang), sin(puck_ang))
	# Cross product tells which angular sweep direction pushes the puck along aim_xz!
	var cross_z: float = radial_xz.x * aim_xz.y - radial_xz.y * aim_xz.x
	var sweep_sign: float = 1.0 if cross_z >= 0.0 else -1.0

	swing_windup_angle = wrapf(puck_ang - sweep_sign * 0.95, -PI, PI)
	swing_follow_angle = wrapf(puck_ang + sweep_sign * 0.95, -PI, PI)
	swing_loft = loft
	swing_state = "windup"
	swing_timer = windup_time


func _step_swing_state(delta: float, cur_skater: Skater) -> bool:
	if swing_state == "idle":
		return false
	swing_timer -= delta
	if swing_state == "windup":
		cur_skater.set_stick_control(swing_windup_angle, 1.48, swing_loft)
		if swing_timer <= 0.0:
			swing_state = "followthrough"
			swing_timer = 0.20
		return true
	elif swing_state == "followthrough":
		cur_skater.set_stick_control(swing_follow_angle, 1.62, swing_loft)
		if swing_timer <= 0.0:
			swing_state = "cooldown"
			swing_timer = 0.22
		return true
	elif swing_state == "cooldown":
		if swing_timer <= 0.0:
			swing_state = "idle"
		return false
	return false


func handle(delta: float, cur_skater: Skater) -> void:
	self.skater = cur_skater
	faceoff_react_timer = -1.0

	var forward_dir: float = 1.0 if cur_skater.home_team else -1.0
	var defend_x: float = Globals.HOME_GOAL_X if cur_skater.home_team else Globals.AWAY_GOAL_X
	var attack_x: float = Globals.AWAY_GOAL_X if cur_skater.home_team else Globals.HOME_GOAL_X

	puck = Globals.get_closest_active_puck(cur_skater.global_position)
	var puck_pos: Vector3 = puck.global_position if puck != null else Vector3.ZERO

	# Dedicated Shootout AI: skate in, manually guide the puck, and whip a 3D stick shot!
	if Globals.manager != null and Globals.manager.anim_manager != null \
			and Globals.manager.anim_manager.current_phase == AnimationManager.Phase.SHOOTOUT_ACTIVE:
		if cur_skater != Globals.manager.shootout_shooter:
			cur_skater.impulse(0.0, 0.0)
			return
		var to_goal: Vector3 = Vector3(attack_x, 0.0, sin(float(Globals.ticks) * 0.06) * 1.1) - puck_pos
		to_goal.y = 0.0
		var aim_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3(forward_dir, 0.0, 0.0)
		var dist_puck: float = cur_skater.global_position.distance_to(puck_pos)
		if _step_swing_state(delta, cur_skater):
			cur_skater.impulse(aim_dir.x * 0.5, aim_dir.z * 0.5)
			return
		if dist_puck < 2.2 and absf(puck_pos.x - attack_x) < 11.5:
			var target_z: float = -0.85 if randf() < 0.5 else 0.85
			for child in Globals.manager.get_children():
				if child is Goalie and child.home_team != cur_skater.home_team:
					target_z = -0.85 if child.global_position.z > 0.0 else 0.85
					break
			var shot_dir: Vector3 = (Vector3(attack_x, 0.0, target_z) - puck_pos).normalized()
			_start_physical_swing(cur_skater, puck_pos, shot_dir, 0.80, 0.16)
			return
		var behind_puck: Vector3 = puck_pos - aim_dir * 0.95
		var d_move: Vector3 = behind_puck - cur_skater.global_position
		d_move.y = 0.0
		var mv: Vector3 = d_move.normalized() if d_move.length() > 0.2 else aim_dir
		cur_skater.impulse(mv.x, mv.z)
		var to_p: Vector3 = puck_pos - cur_skater.global_position
		cur_skater.set_stick_control(atan2(to_p.z, to_p.x), clampf(to_p.length(), 0.9, 1.65), 0.0)
		return

	if not team_strategies.has(cur_skater.home_team):
		team_strategies[cur_skater.home_team] = 4
		next_strategy_switch[cur_skater.home_team] = Globals.ticks + randi_range(600, 1200)
	if Globals.ticks >= next_strategy_switch[cur_skater.home_team]:
		team_strategies[cur_skater.home_team] = randi_range(1, 4)
		next_strategy_switch[cur_skater.home_team] = Globals.ticks + randi_range(600, 1200)

	var difficulty: int = Globals.home_ai_difficulty if cur_skater.home_team else Globals.away_ai_difficulty
	var current_strategy: int = team_strategies[cur_skater.home_team]
	if difficulty == 1:
		current_strategy = 2
	elif difficulty == 2:
		current_strategy = 5

	if last_health == 0.0:
		last_health = cur_skater.health
	if cur_skater.health < last_health:
		anger += (last_health - cur_skater.health) * (10.0 if difficulty >= 1 else 3.0)
	last_health = cur_skater.health
	anger = maxf(0.0, anger - delta * 10.0)
	if anger >= max_anger:
		is_angry = true
	if anger <= 0.0:
		is_angry = false

	var index: int = cur_skater.get_index()
	var dist_to_puck: float = cur_skater.global_position.distance_to(puck_pos) if puck != null else 999.0
	var is_close_to_puck: bool = (puck != null and dist_to_puck < 2.25)

	var team_has_puck: bool = false
	var other_team_has_puck: bool = false
	if puck != null and puck.last_touch_skater != null and is_instance_valid(puck.last_touch_skater):
		if puck.last_touch_skater.global_position.distance_to(puck_pos) < 3.2:
			if puck.last_touch_skater.home_team == cur_skater.home_team:
				team_has_puck = true
			else:
				other_team_has_puck = true

	var target_pos: Vector3 = cur_skater.global_position
	var swinging_now: bool = _step_swing_state(delta, cur_skater)

	var angry_target: Skater = null
	if is_angry:
		var min_d: float = INF
		for s in cur_skater.get_tree().get_nodes_in_group("skaters"):
			if s is Skater and s.home_team != cur_skater.home_team and not s.is_out_of_play():
				var d: float = cur_skater.global_position.distance_squared_to(s.global_position)
				if d < min_d:
					min_d = d
					angry_target = s

	if angry_target != null:
		target_pos = angry_target.global_position
		if cur_skater.global_position.distance_to(target_pos) < 2.1:
			if cur_skater.get_grabbed_skater() == null and randf() < 0.3:
				cur_skater.do_grab(true)
			else:
				cur_skater.do_check()
			anger = 0.0
			is_angry = false
	elif is_close_to_puck:
		# We're in stick range of the live 3D puck! Decide whether to pass, shoot, or skate/guide it up ice.
		var want_dir := Vector3(forward_dir, 0.0, 0.0)
		var should_swing: bool = false
		var want_loft: float = 0.0

		if cur_skater.pass_call_target != null and is_instance_valid(cur_skater.pass_call_target):
			var mate_lead: Vector3 = cur_skater.pass_call_target.global_position + cur_skater.pass_call_target.linear_velocity * 0.35
			var to_mate: Vector3 = mate_lead - puck_pos
			to_mate.y = 0.0
			if to_mate.length_squared() > 0.25:
				want_dir = to_mate.normalized()
				should_swing = true
				want_loft = 0.12
				cur_skater.pass_call_target = null
		else:
			var shot_range: float = 16.5 if difficulty >= 1 else 12.0
			if difficulty == 2:
				shot_range = 20.0
			if absf(puck_pos.x - attack_x) < shot_range:
				var target_z: float = randf_range(-0.85, 0.85)
				if Globals.manager:
					for child in Globals.manager.get_children():
						if child is Goalie and child.home_team != cur_skater.home_team:
							target_z = -0.82 if child.global_position.z > 0.0 else 0.82
							break
				var to_net: Vector3 = Vector3(attack_x, 0.0, target_z) - puck_pos
				to_net.y = 0.0
				want_dir = to_net.normalized()
				should_swing = true
				want_loft = 0.65 if randf() < 0.65 else 0.15
			else:
				# Guide the puck toward the attacking zone (or pass to forward teammate occasionally)
				var mate: Skater = get_most_forward_teammate()
				if mate != null and (mate.global_position.x - cur_skater.global_position.x) * forward_dir > 4.0 and randf() < (0.04 if difficulty >= 1 else 0.015):
					var to_mate: Vector3 = (mate.global_position + mate.linear_velocity * 0.35) - puck_pos
					to_mate.y = 0.0
					if to_mate.length_squared() > 1.0:
						want_dir = to_mate.normalized()
						should_swing = true
						want_loft = 0.10
				else:
					var to_zone: Vector3 = Vector3(attack_x, 0.0, clampf(puck_pos.z * 0.7, -7.0, 7.0)) - puck_pos
					to_zone.y = 0.0
					want_dir = to_zone.normalized() if to_zone.length_squared() > 0.1 else Vector3(forward_dir, 0.0, 0.0)

		# Skate to the behind-the-puck leverage point
		target_pos = puck_pos - want_dir * 0.92
		if not swinging_now:
			if should_swing and swing_state == "idle":
				var to_p: Vector3 = puck_pos - cur_skater.global_position
				to_p.y = 0.0
				if to_p.length() < 1.9:
					_start_physical_swing(cur_skater, puck_pos, want_dir, want_loft, 0.16 if difficulty >= 1 else 0.24)
			else:
				# Gentle stick-pushing / carrying up-ice
				var to_p: Vector3 = puck_pos - cur_skater.global_position
				to_p.y = 0.0
				var p_ang: float = atan2(to_p.z, to_p.x)
				var wobble: float = sin(float(Globals.ticks) * 0.12 + float(cur_skater.get_instance_id() % 17)) * 0.28
				cur_skater.set_stick_control(wrapf(p_ang + wobble, -PI, PI), clampf(to_p.length() + 0.15, 0.9, 1.65), 0.0)
	else:
		# Off-puck positioning & chasing
		match current_strategy:
			1:
				if is_delegated_chaser():
					target_pos = puck_pos
				else:
					if current_random_spot == Vector3.ZERO or cur_skater.global_position.distance_to(current_random_spot) < 1.8:
						current_random_spot = Vector3(randf_range(-20.0, 20.0), 0.0, randf_range(-10.0, 10.0))
					target_pos = current_random_spot
			2:
				if is_delegated_chaser():
					target_pos = puck_pos
					if difficulty >= 1 and other_team_has_puck and dist_to_puck < 2.4 and randf() < 0.008 * float(difficulty):
						cur_skater.do_check()
				else:
					var opp: Skater = get_opponent_skater_to_ram()
					if opp != null:
						target_pos = opp.global_position
						if difficulty >= 1 and cur_skater.global_position.distance_to(target_pos) < 2.2 and randf() < 0.006 * float(difficulty):
							if cur_skater.get_grabbed_skater() == null and randf() < 0.3:
								cur_skater.do_grab(true)
							else:
								cur_skater.do_check()
					else:
						target_pos = Vector3(defend_x, 0.0, 0.0)
			3:
				going_for_puck_timer -= delta
				if going_for_puck_timer <= 0.0:
					going_for_puck_timer = randf_range(0.5, 2.0)
					going_for_puck = randf() < 0.35
				target_pos = puck_pos if (going_for_puck and puck != null) else cur_skater.global_position
			5:
				if is_delegated_chaser():
					target_pos = puck_pos
					if dist_to_puck < 2.6 and randf() < 0.012 * float(difficulty):
						cur_skater.do_check()
				else:
					if team_has_puck:
						if index == 1:
							target_pos = Vector3(attack_x - forward_dir * 5.0, 0.0, sin(float(Globals.ticks) * 0.03) * 3.5)
						else:
							target_pos = get_preferred_spot(true, index, attack_x, defend_x, forward_dir)
					else:
						var opp: Skater = get_opponent_skater_to_ram()
						if opp != null and opp.global_position.x * forward_dir > 0.0:
							target_pos = opp.global_position
							if cur_skater.global_position.distance_to(target_pos) < 2.3 and randf() < 0.008 * float(difficulty):
								cur_skater.do_check()
						else:
							target_pos = get_preferred_spot(false, index, attack_x, defend_x, forward_dir)
			_:
				if not team_has_puck and is_delegated_chaser():
					target_pos = puck_pos
				else:
					target_pos = get_preferred_spot(team_has_puck, index, attack_x, defend_x, forward_dir)

		# Hold stick ready toward the puck when skating off-puck
		if not swinging_now and puck != null:
			var to_p: Vector3 = puck_pos - cur_skater.global_position
			to_p.y = 0.0
			if to_p.length_squared() > 0.01:
				cur_skater.set_stick_control(atan2(to_p.z, to_p.x), 1.35, 0.0)

	if cur_skater.get_grabbed_skater() != null and randf() < 0.02:
		cur_skater.release_grab()

	# Steer smoothly with obstacle avoidance around nets & skaters
	var diff_pos: Vector3 = target_pos - cur_skater.global_position
	diff_pos.y = 0.0
	var dist: float = diff_pos.length()
	if dist > 0.45:
		var dir: Vector3 = diff_pos / dist
		var avoidance := Vector3.ZERO
		for gx in [Globals.HOME_GOAL_X, Globals.AWAY_GOAL_X]:
			var g_pos := Vector3(gx, 0.0, 0.0)
			var gd: float = cur_skater.global_position.distance_to(g_pos)
			if gd < 3.2 and gd > 0.01:
				var to_obs: Vector3 = (g_pos - cur_skater.global_position) / gd
				if dir.dot(to_obs) > 0.2:
					var tang := Vector3(-to_obs.z, 0.0, to_obs.x)
					if dir.dot(tang) < 0.0:
						tang = -tang
					avoidance += (-to_obs * 0.5 + tang * 1.4) * (1.0 - gd / 3.2)
		if avoidance.length_squared() > 0.001:
			dir = (dir + avoidance).normalized()
		cur_skater.impulse(dir.x, dir.z)
	else:
		cur_skater.impulse(0.0, 0.0)
