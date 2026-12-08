class_name Goal3D
extends Node3D

@export var goal_id: String = "HomeGoal" # "HomeGoal" (at -X, mouth faces +X) or "AwayGoal" (at +X, mouth faces -X)

var goal_light: OmniLight3D = null
var goal_lamp_mat: StandardMaterial3D = null
var light_flash_timer: float = 0.0
var sensor_area: Area3D = null


func _ready() -> void:
	_build_goal_geometry()


func _process(delta: float) -> void:
	if light_flash_timer > 0.0:
		light_flash_timer = maxf(0.0, light_flash_timer - delta)
		var pulse: float = 0.5 + 0.5 * sin(light_flash_timer * 24.0)
		if goal_light:
			goal_light.visible = true
			goal_light.light_energy = 2.0 + pulse * 8.0
		if goal_lamp_mat:
			goal_lamp_mat.emission_energy_multiplier = 2.0 + pulse * 5.0
	else:
		if goal_light:
			goal_light.visible = false
		if goal_lamp_mat:
			goal_lamp_mat.emission_energy_multiplier = 0.0


func trigger_goal_light(duration: float = 3.5) -> void:
	light_flash_timer = duration


func _build_goal_geometry() -> void:
	var hw: float = Globals.GOAL_HALF_WIDTH
	var h: float = Globals.GOAL_HEIGHT
	var d: float = Globals.GOAL_DEPTH
	var post_r: float = 0.055
	# Local space: goal mouth is at x = 0 facing +X; net extends to x = -d.
	# For AwayGoal, the node itself is rotated 180 deg around Y (or scaled/rotated) so mouth faces -X.

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.88, 0.10, 0.12)
	red_mat.metallic = 0.45
	red_mat.roughness = 0.3

	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.42)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.roughness = 0.8
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Visuals
	var vis := Node3D.new()
	vis.name = "Visuals"
	add_child(vis)

	# Left & Right front posts
	for sz in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = post_r
		cyl.bottom_radius = post_r
		cyl.height = h
		post.mesh = cyl
		post.position = Vector3(0.0, h * 0.5, sz * hw)
		post.material_override = red_mat
		vis.add_child(post)

		# Back vertical support
		var bpost := MeshInstance3D.new()
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = post_r * 0.75
		bcyl.bottom_radius = post_r * 0.75
		bcyl.height = h * 0.92
		bpost.mesh = bcyl
		bpost.position = Vector3(-d, h * 0.46, sz * (hw * 0.86))
		bpost.material_override = red_mat
		vis.add_child(bpost)

		# Top side bar
		var tbar := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(d, post_r * 1.4, post_r * 1.4)
		tbar.mesh = tbox
		tbar.position = Vector3(-d * 0.5, h - 0.04, sz * (hw * 0.93))
		tbar.material_override = red_mat
		vis.add_child(tbar)

		# Bottom side bar
		var bbar := MeshInstance3D.new()
		var bbox := BoxMesh.new()
		bbox.size = Vector3(d, post_r * 1.4, post_r * 1.4)
		bbar.mesh = bbox
		bbar.position = Vector3(-d * 0.5, post_r, sz * (hw * 0.93))
		bbar.material_override = red_mat
		vis.add_child(bbar)

	# Crossbar
	var crossbar := MeshInstance3D.new()
	var cb_cyl := CylinderMesh.new()
	cb_cyl.top_radius = post_r
	cb_cyl.bottom_radius = post_r
	cb_cyl.height = hw * 2.0 + post_r * 2.0
	crossbar.mesh = cb_cyl
	crossbar.position = Vector3(0.0, h, 0.0)
	crossbar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	crossbar.material_override = red_mat
	vis.add_child(crossbar)

	# Back bottom & top bars
	for by in [post_r, h * 0.92]:
		var back_bar := MeshInstance3D.new()
		var bbc := CylinderMesh.new()
		bbc.top_radius = post_r * 0.8
		bbc.bottom_radius = post_r * 0.8
		bbc.height = hw * 1.72
		back_bar.mesh = bbc
		back_bar.position = Vector3(-d, by, 0.0)
		back_bar.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		back_bar.material_override = red_mat
		vis.add_child(back_bar)

	# Netting panels (back, left, right, top)
	var back_net := MeshInstance3D.new()
	var bnm := BoxMesh.new()
	bnm.size = Vector3(0.04, h * 0.94, hw * 1.85)
	back_net.mesh = bnm
	back_net.position = Vector3(-d, h * 0.47, 0.0)
	back_net.material_override = net_mat
	vis.add_child(back_net)

	for sz in [-1.0, 1.0]:
		var side_net := MeshInstance3D.new()
		var snm := BoxMesh.new()
		snm.size = Vector3(d, h * 0.96, 0.04)
		side_net.mesh = snm
		side_net.position = Vector3(-d * 0.5, h * 0.48, sz * (hw * 0.94))
		side_net.material_override = net_mat
		vis.add_child(side_net)

	var top_net := MeshInstance3D.new()
	var tnm := BoxMesh.new()
	tnm.size = Vector3(d, 0.04, hw * 1.92)
	top_net.mesh = tnm
	top_net.position = Vector3(-d * 0.5, h - 0.02, 0.0)
	top_net.material_override = net_mat
	vis.add_child(top_net)

	# Goal Light Lamp behind the net
	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.16
	lm.height = 0.32
	lamp.mesh = lm
	lamp.position = Vector3(-d - 0.35, h + 0.35, 0.0)
	goal_lamp_mat = StandardMaterial3D.new()
	goal_lamp_mat.albedo_color = Color(0.85, 0.12, 0.12)
	goal_lamp_mat.emission_enabled = true
	goal_lamp_mat.emission = Color(1.0, 0.1, 0.08)
	goal_lamp_mat.emission_energy_multiplier = 0.0
	lamp.material_override = goal_lamp_mat
	vis.add_child(lamp)

	goal_light = OmniLight3D.new()
	goal_light.position = Vector3(-d - 0.35, h + 0.65, 0.0)
	goal_light.light_color = Color(1.0, 0.12, 0.08)
	goal_light.omni_range = 14.0
	goal_light.visible = false
	add_child(goal_light)

	# Physics: Posts & Crossbar (metallic high bounce!)
	var posts_body := StaticBody3D.new()
	posts_body.name = "PostsBody"
	posts_body.collision_layer = 1
	posts_body.collision_mask = 14
	var post_phys := PhysicsMaterial.new()
	post_phys.friction = 0.1
	post_phys.bounce = 0.72
	posts_body.physics_material_override = post_phys
	add_child(posts_body)

	for sz in [-1.0, 1.0]:
		var pcol := CollisionShape3D.new()
		var pcyl := CylinderShape3D.new()
		pcyl.radius = post_r * 1.15
		pcyl.height = h
		pcol.shape = pcyl
		pcol.position = Vector3(0.0, h * 0.5, sz * hw)
		posts_body.add_child(pcol)

	var cb_col := CollisionShape3D.new()
	var cbcyl := CylinderShape3D.new()
	cbcyl.radius = post_r * 1.15
	cbcyl.height = hw * 2.0
	cb_col.shape = cbcyl
	cb_col.position = Vector3(0.0, h, 0.0)
	cb_col.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	posts_body.add_child(cb_col)

	# Physics: Net walls (soft absorption so pucks stay in net & skaters cannot enter back)
	var net_body := StaticBody3D.new()
	net_body.name = "NetBody"
	net_body.collision_layer = 1
	net_body.collision_mask = 14
	var net_phys := PhysicsMaterial.new()
	net_phys.friction = 0.85
	net_phys.bounce = 0.08
	net_body.physics_material_override = net_phys
	add_child(net_body)

	var back_col := CollisionShape3D.new()
	var back_box := BoxShape3D.new()
	back_box.size = Vector3(0.18, h, hw * 2.0)
	back_col.shape = back_box
	back_col.position = Vector3(-d - 0.06, h * 0.5, 0.0)
	net_body.add_child(back_col)

	for sz in [-1.0, 1.0]:
		var scol := CollisionShape3D.new()
		var sbox := BoxShape3D.new()
		sbox.size = Vector3(d, h, 0.16)
		scol.shape = sbox
		scol.position = Vector3(-d * 0.5, h * 0.5, sz * (hw + 0.05))
		net_body.add_child(scol)

	var tcol := CollisionShape3D.new()
	var tbox_s := BoxShape3D.new()
	tbox_s.size = Vector3(d, 0.14, hw * 2.0)
	tcol.shape = tbox_s
	tcol.position = Vector3(-d * 0.5, h + 0.05, 0.0)
	net_body.add_child(tcol)

	# Goal Line Sensor Area3D (placed completely inside the goal mouth behind x = -0.18)
	sensor_area = Area3D.new()
	sensor_area.name = "GoalSensor"
	sensor_area.collision_layer = 32
	sensor_area.collision_mask = 2
	sensor_area.monitoring = true
	var area_col := CollisionShape3D.new()
	var area_box := BoxShape3D.new()
	area_box.size = Vector3(d - 0.34, h - 0.12, hw * 2.0 - 0.24)
	area_col.shape = area_box
	area_col.position = Vector3(-0.22 - (d - 0.34) * 0.5, (h - 0.12) * 0.5, 0.0)
	sensor_area.add_child(area_col)
	add_child(sensor_area)
	sensor_area.body_entered.connect(_on_goal_sensor_body_entered)


func _on_goal_sensor_body_entered(body: Node3D) -> void:
	if not (body is Puck):
		return
	var puck: Puck = body as Puck
	if Globals.manager == null:
		return

	if Globals.manager.is_practice:
		trigger_goal_light(1.5)
		Globals.play_sound_at("GoalHome", global_position, false)
		puck.home.call_deferred()
		return

	var resolved_name: String = goal_id if goal_id != "" else name
	if "anim_manager" in Globals.manager and Globals.manager.anim_manager != null:
		if Globals.manager.anim_manager.current_phase == AnimationManager.Phase.SHOOTOUT_ACTIVE:
			trigger_goal_light(2.5)
			if Globals.manager.has_method("on_shootout_goal"):
				Globals.manager.on_shootout_goal(resolved_name)
			return
		if Globals.manager.anim_manager.current_phase != AnimationManager.Phase.PLAYING:
			return

	trigger_goal_light(3.5)

	if not puck.shot_on_goal_counted and puck.last_possessor != "":
		if not Globals.shot_stats.has(puck.last_possessor):
			Globals.shot_stats[puck.last_possessor] = 0
		Globals.shot_stats[puck.last_possessor] += 1
		if not puck.last_possessor_info.is_empty():
			var info: Dictionary = puck.last_possessor_info
			Globals.record_skater_stat(
				int(info.get("team_index", -1)),
				bool(info.get("home_team", false)),
				int(info.get("number", 0)),
				str(info.get("name", "")),
				"shots",
				1
			)
		puck.shot_on_goal_counted = true

	Globals.manager.last_scoring_puck = puck
	Globals.manager.goal_scored(
		resolved_name,
		puck.last_possessor,
		puck.assist_possessor,
		puck.last_possessor_info,
		puck.assist_possessor_info
	)
	if "anim_manager" in Globals.manager and Globals.manager.anim_manager != null:
		Globals.manager.anim_manager.on_goal_scored(resolved_name == "AwayGoal")
	else:
		for p in get_tree().get_nodes_in_group("pucks"):
			if p.has_method("home"):
				p.home.call_deferred()
		for s in get_tree().get_nodes_in_group("skaters"):
			if s.has_method("home"):
				s.home.call_deferred()
