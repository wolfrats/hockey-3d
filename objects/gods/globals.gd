extends CanvasLayer

var home_color: Color
var away_color: Color
var skater_textures: Dictionary = {}
var home_textures: Dictionary = {}
var away_textures: Dictionary = {}
var referee_textures: Dictionary = {}
var home_goalie_textures: Dictionary = {}
var away_goalie_textures: Dictionary = {}
var home_shader_material: ShaderMaterial = ShaderMaterial.new()
var away_shader_material: ShaderMaterial = ShaderMaterial.new()
var fan_textures: Dictionary = {}
var digit_images: Dictionary = {}
var number_textures: Dictionary = {}
var unit_box_mesh: BoxMesh = null


func get_unit_box_mesh() -> BoxMesh:
	if unit_box_mesh == null:
		unit_box_mesh = BoxMesh.new()
		unit_box_mesh.size = Vector3.ONE
	return unit_box_mesh

var ticks: int = 0
var period_length: float = 120.0
var  helmet_color: Color = Color.from_rgba8(16, 100, 174)
var shirt_color: Color = Color.from_rgba8(96, 176, 248)
var skate_color: Color = Color.from_rgba8(96, 255, 248)
const hair_color = Color("5B3225FF")
const eye_color = Color("086D40FF")
const skin_tone = Color("F88070FF")
const nose_color = Color("C3694DFF")

const DEVICE_KEYBOARD_1: int = -2
const DEVICE_KEYBOARD_2: int = -3

const KEYBOARD_ACTIONS: Array[String] = [
	"skate_up", "skate_down", "skate_left", "skate_right",
	"shoot", "pass", "check", "grab", "sprint", "swap"
]

const GAMEPAD_ACTIONS: Array[String] = [
	"shoot", "pass", "check", "grab", "sprint", "swap"
]

const ACTION_LABELS: Dictionary = {
	"skate_up": "Skate Forward",
	"skate_down": "Skate Back",
	"skate_left": "Skate Left",
	"skate_right": "Skate Right",
	"shoot": "Shoot (Auto-Stick) / Blade Loft (Fight: Cross)",
	"pass": "Pass / Call for Pass (Fight: Uppercut)",
	"check": "Check (Fight: Jab)",
	"grab": "Grab / Hold (Fight: Block)",
	"sprint": "Sprint (Fight: Block)",
	"swap": "Swap Skater",
}

const ACTION_SHORT_LABELS: Dictionary = {
	"skate_up": "Fwd",
	"skate_down": "Back",
	"skate_left": "Left",
	"skate_right": "Right",
	"shoot": "Shoot",
	"pass": "Pass",
	"check": "Check",
	"grab": "Grab",
	"sprint": "Sprint",
	"swap": "Swap",
}

# Shared 3D Rink Geometry Constants (meters)
const RINK_HALF_LENGTH: float = 30.0
const RINK_HALF_WIDTH: float = 14.0
const RINK_CORNER_RADIUS: float = 7.5
const HOME_GOAL_X: float = -23.5
const AWAY_GOAL_X: float = 23.5
const GOAL_HALF_WIDTH: float = 1.25
const GOAL_HEIGHT: float = 1.45
const GOAL_DEPTH: float = 1.25
const BLUE_LINE_X: float = 7.8
const FACEOFF_ZONE_X: float = 16.5
const FACEOFF_ZONE_Z: float = 6.2
const BENCH_Z: float = -14.2
const HOME_BENCH_X: float = -6.5
const AWAY_BENCH_X: float = 6.5
const PENALTY_BOX_Z: float = 14.6

const DEFAULT_KB1_BINDINGS: Dictionary = {
	"skate_up": KEY_W,
	"skate_down": KEY_S,
	"skate_left": KEY_A,
	"skate_right": KEY_D,
	"shoot": KEY_SPACE,
	"pass": KEY_F,
	"check": KEY_E,
	"grab": KEY_M,
	"sprint": KEY_SHIFT,
	"swap": KEY_Q,
}

const DEFAULT_KB2_BINDINGS: Dictionary = {
	"skate_up": KEY_UP,
	"skate_down": KEY_DOWN,
	"skate_left": KEY_LEFT,
	"skate_right": KEY_RIGHT,
	"shoot": KEY_SLASH,
	"pass": KEY_PERIOD,
	"check": KEY_COMMA,
	"grab": KEY_APOSTROPHE,
	"sprint": KEY_SEMICOLON,
	"swap": KEY_BRACKETRIGHT,
}

const DEFAULT_JOYPAD_BINDINGS: Dictionary = {
	"shoot": {"type": "button", "code": JOY_BUTTON_X},
	"pass": {"type": "button", "code": JOY_BUTTON_A},
	"check": {"type": "button", "code": JOY_BUTTON_B},
	"grab": {"type": "button", "code": JOY_BUTTON_RIGHT_SHOULDER},
	"sprint": {"type": "button", "code": JOY_BUTTON_LEFT_SHOULDER},
	"swap": {"type": "button", "code": JOY_BUTTON_Y},
}

var player_devices: Array[int] = []
var player_teams: Array[int] = []
var player_auto_swap: Array[bool] = []
var player_auto_stick: Array[int] = [] # AutoStickMode per player slot
var device_auto_stick: Dictionary = {} # device_id -> int (AutoStickMode, persisted per-device preference)

enum AutoStickMode {
	OFF = 0,
	ON_ALWAYS = 1,
	ON_FOR_OFFENSE = 2,
}
var player_colors: Array[Color] = [Color.RED, Color.BLUE, Color.GREEN, Color.YELLOW]
var player_colors_map = {}
var keyboard_bindings: Dictionary = {} # device_id (-2 or -3) -> Dictionary[action -> int physical_keycode]
var joypad_bindings: Dictionary = {}   # device_id (0, 1, ...) -> Dictionary[action -> {"type": String, "code": int}]

var scorer_stats: Dictionary = {}
var assist_stats: Dictionary = {}
var shot_stats: Dictionary = {}
var faceoff_won_stats: Dictionary = {}
var penalty_stats: Dictionary = {}
var check_stats: Dictionary = {}
var hit_stats: Dictionary = {}
var down_stats: Dictionary = {}
var skater_match_stats: Dictionary = {}
var match_goals: Array[Dictionary] = []
var match_home_score: int = 0
var match_away_score: int = 0
var match_ended_in: String = ""
var match_shootout_home: int = 0
var match_shootout_away: int = 0
var match_mode_played: int = 0

enum MatchMode {
	MODE_5V5 = 0,
	MODE_4V4 = 1,
	MODE_3V3 = 2,
	MODE_5V5_2_PUCKS = 3,
	MODE_SHOOTOUT = 4,
}

const MATCH_MODE_LABELS: Array[String] = [
	"5v5",
	"4v4",
	"3v3",
	"5v5 (2 Pucks)",
	"Shootout Only",
]

var home_team_index: int = 0
var away_team_index: int = 1
var allow_goalie_control: bool = false
var home_ai_difficulty: int = 0
var away_ai_difficulty: int = 0
var match_mode: int = MatchMode.MODE_5V5
var ot_mode: int = 2 # 0 = Ties Allowed, 1 = 3v3 Sudden Death OT, 2 = 3v3 OT + Shootout
var sfx_volume: float = 1.0
var sounds: Dictionary[String, AudioStreamPlayer2D] = {}
var menu_opened: bool = false
var manager: Manager = null

const FIRST_NAMES: Array[String] = [
	"Gordie", "Bobby", "Wayne", "Mario", "Jaromir", "Teemu", "Pavel", "Sergei",
	"Mats", "Saku", "Henrik", "Daniel", "Patrick", "Martin", "Dominik", "Brett",
	"Cam", "Ray", "Paul", "Steve", "Joe", "Peter", "Mike", "Chris",
	"Scott", "Nick", "Phil", "Alex", "Sid", "Connor", "Auston", "Nathan",
	"Leon", "Cale", "Quinn", "Jack", "Tage", "Mitch", "Brad", "Patrice",
	"Anze", "Drew", "Brent", "Shea", "Zdeno", "Tuukka", "Carey", "Marc",
	"Claude", "Danny", "Bernie", "Rocco", "Biff", "Moose", "Spud", "Rusty"
]

const LAST_NAMES: Array[String] = [
	"Howe", "Orr", "Gretz", "Lemieux", "Jagr", "Selanne", "Datsyuk", "Fedorov",
	"Sundin", "Koivu", "Zetterberg", "Sedin", "Roy", "Brodeur", "Hasek", "Hull",
	"Neely", "Bourque", "Kariya", "Yzerman", "Sakic", "Forsberg", "Modano", "Pronger",
	"Niedermayer", "Lidstrom", "Kessel", "Ovechkin", "Crosby", "McDavid", "Matthews", "MacKinnon",
	"Draisaitl", "Makar", "Hughes", "Eichel", "Thompson", "Marner", "Marchand", "Bergeron",
	"Kopitar", "Doughty", "Burns", "Weber", "Chara", "Rask", "Price", "Fleury",
	"Giroux", "Briere", "Parent", "Brawler", "Knuckles", "Slapshot", "Zamboni", "Biscuit"
]

var save_path = "user://settings.cfg"
var rosters_path = "user://rosters.json"
var team_rosters: Dictionary = {}
var use_onscreen_controls: bool = DisplayServer.is_touchscreen_available()

var texture_logo_offsets = {
	"Grab Down": [{
		"x": 88,
		"y" : 109 - 4,
		"offsetx": 0,
	}],
	"Skate Down": [{
		"x": 88,
		"y" : 109  - 4,
		"offsetx": 0,
	},
	{
		"x": 87,
		"y" : 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 86,
		"y" : 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 87,
		"y" : 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 89,
		"y" : 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 90,
		"y" : 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 89,
		"y" : 109 - 4,
		"offsetx": 0,
	}],
	"Pummel Down": [{
		"x": 88,
		"y" : 109 - 4,
		"offsetx": 0,
	}],
	"Check Down": [{
		"x": 88,
		"y" : 109 - 4,
		"offsetx": 0,
	}],
	#"Skate Left": [{
	#	"x": 94,
	#	"y" : 109,
	#	"offsetx": 16,
	#}],
	#"Check Left": [{
	#	"x": 94,
	#	"y" : 109,
	#	"offsetx": 16,
	#}],
	#"Glide Left": [{
	#	"x": 94,
	#	"y" : 109,
	#	"offsetx": 16,
	#}],
	#"Grab Left": [{
	#	"x": 94,
	#	"y" : 109,
	#	"offsetx": 16,
	#}],
	#"Shoot Left": [{
	#	"x": 94,
	#	"y" : 109,
	#	"offsetx": 16,
	#}],
}

var texture_number_offsets = {
	"Grab Up": [{
		"x": 88,
		"y": 109 - 4,
		"offsetx": 0,
	}],
	"Skate Up": [{
		"x": 88,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 87,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 86,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 87,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 89,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 90,
		"y": 109 - 4,
		"offsetx": 0,
	},
	{
		"x": 89,
		"y": 109 - 4,
		"offsetx": 0,
	}],
	"Pummel Up": [{
		"x": 88,
		"y": 109 - 4,
		"offsetx": 0,
	}],
	"Check Up": [{
		"x": 88,
		"y": 109 - 4,
		"offsetx": 0,
	}],
	"Die 1": [{
		"x": 92,
		"y": 95,
		"offsetx": 0,
		"rotation": -PI / 4.0,
	}],
}

func _init() -> void:
	load_settings()
	load_or_generate_rosters()
	var sprites = [
		"Skate Left", "Skate Down", "Skate Up", "Glide Left", "Check Left", "Check Down", "Check Up",
		"Grab Left", "Grab Down", "Grab Up", "Pummel Down", "Pummel Up", "Shoot Left", "Die 1", "Celly 1",
		"Fight", "Fight Move", "Fight Jab", "Fight Cross", "Fight Uppercut"
	]
	for t in ["light", "medium", "heavy"]:
		for s in sprites:
			var tex = load("res://sprites/" + t + "/" + s + ".png")
			skater_textures[t + "/" + s] = tex
	update_team_textures()
	generate_referee_textures()
	for x in range(0, len(player_colors)):
		player_colors_map["Player %d" % [x + 1]] = player_colors[x].to_html(false)
	home_shader_material.shader = preload("res://shaders/skater.gdshader")
	home_shader_material.set("shader_parameter/helmet", helmet_color);
	home_shader_material.set("shader_parameter/shirt", shirt_color);
	home_shader_material.set("shader_parameter/pants", skate_color);
	home_shader_material.set("shader_parameter/skin", color_to_vec4(skin_tone));
	home_shader_material.set("shader_parameter/nose", color_to_vec4(nose_color));
	home_shader_material.set("shader_parameter/eye", color_to_vec4(eye_color));
	home_shader_material.set("shader_parameter/replace_skin", color_to_vec4(skin_tone));
	home_shader_material.set("shader_parameter/replace_nose", color_to_vec4(nose_color));
	home_shader_material.set("shader_parameter/replace_eye", color_to_vec4(eye_color));
	home_shader_material.set("shader_parameter/draw_logo", false);
	home_shader_material.set("shader_parameter/draw_number", false);
	home_shader_material.set("shader_parameter/overlay_rotation", 0.0);
	home_shader_material.set("shader_parameter/overlay_flip_x", false);
	away_shader_material.shader = preload("res://shaders/skater.gdshader")
	away_shader_material.set("shader_parameter/helmet", helmet_color);
	away_shader_material.set("shader_parameter/shirt", shirt_color);
	away_shader_material.set("shader_parameter/pants", skate_color);
	away_shader_material.set("shader_parameter/skin", color_to_vec4(skin_tone));
	away_shader_material.set("shader_parameter/nose", color_to_vec4(nose_color));
	away_shader_material.set("shader_parameter/eye", color_to_vec4(eye_color));
	away_shader_material.set("shader_parameter/replace_skin", color_to_vec4(skin_tone));
	away_shader_material.set("shader_parameter/replace_nose", color_to_vec4(nose_color));
	away_shader_material.set("shader_parameter/replace_eye", color_to_vec4(eye_color));
	away_shader_material.set("shader_parameter/draw_logo", false);
	away_shader_material.set("shader_parameter/draw_number", false);
	away_shader_material.set("shader_parameter/overlay_rotation", 0.0);
	away_shader_material.set("shader_parameter/overlay_flip_x", false);
func skater_texture(size, action) -> Texture2D:
	return skater_textures[size + "/" + action]#.duplicate()

func generate_referee_textures() -> void:
	var sprites = [
		"Skate Left", "Skate Down", "Skate Up", "Glide Left", "Check Left", "Check Down", "Check Up",
		"Grab Left", "Grab Down", "Grab Up", "Pummel Down", "Pummel Up", "Shoot Left", "Die 1",
		"Celly 1", "Fight", "Fight Move", "Fight Jab", "Fight Cross", "Fight Uppercut"
	]
	for s in sprites:
		var tex = skater_texture("medium", s)
		if tex:
			referee_textures[s] = swap_colors_in_texture_referee(tex)

func _ready() -> void:
	for s in get_node("Sounds").get_children():
		sounds[s.name] = s
	for btn in [JOY_BUTTON_A, JOY_BUTTON_START]:
		var ev = InputEventJoypadButton.new()
		ev.button_index = btn
		if not InputMap.action_has_event("ui_accept", ev):
			InputMap.action_add_event("ui_accept", ev)
	apply_keyboard1_bindings_to_input_map()

func color_to_vec4(color: Color) -> Vector4: 
	return Vector4(color.r, color.g, color.b, color.a)

func update_team_textures() -> void:
	var home_team = StatBook.TEAMS[home_team_index]
	var away_team = StatBook.TEAMS[away_team_index]

	home_color = home_team["body_color"]
	away_color = away_team.get("away_body_color", away_team["body_color"])
	fan_textures = {}
	for gm in ["-X", "-F", "-M"]:
		for s in ["", "-Side"]:
			for p in ["Sit", "Stand"]:
				fan_textures[p + s + gm] = load("res://sprites/fan/" + p + s + gm + ".png")
	var sprites = [
		"Skate Left", "Skate Down", "Skate Up", "Glide Left", "Check Left", "Check Down", "Check Up",
		"Grab Left", "Grab Down", "Grab Up", "Pummel Down", "Pummel Up", "Shoot Left", "Die 1", "Celly 1",
		"Fight", "Fight Move", "Fight Jab", "Fight Cross", "Fight Uppercut"
	]
	for t in ["light", "medium", "heavy"]:
		home_textures[t] = {}
		away_textures[t] = {}
		for s in sprites:
			var tex = skater_texture(t, s)
			if tex:
				home_textures[t][s] = tex # swap_colors_in_texture_multi(tex, home_team["head_color"], home_team["body_color"], home_team["foot_color"])
				away_textures[t][s] = tex # swap_colors_in_texture_multi(tex, away_team.get("away_head_color", away_team["head_color"]), away_team.get("away_body_color", away_team["body_color"]), away_team.get("away_foot_color", away_team["foot_color"]))
	home_shader_material.set("shader_parameter/replace_helmet", home_team["head_color"]);
	home_shader_material.set("shader_parameter/replace_shirt", home_team["body_color"]);
	home_shader_material.set("shader_parameter/replace_sleeve", home_team["body_color"]);
	home_shader_material.set("shader_parameter/replace_pants", home_team["foot_color"]);
	home_shader_material.set("shader_parameter/logo", load("res://sprites/logos/Clip {0}.png".format([home_team["logo"]])));
	away_shader_material.set("shader_parameter/replace_helmet", away_team["away_head_color"]);
	away_shader_material.set("shader_parameter/replace_shirt", away_team["away_body_color"]);
	away_shader_material.set("shader_parameter/replace_sleeve", away_team["body_color"]);
	away_shader_material.set("shader_parameter/replace_pants", away_team["away_foot_color"]);
	away_shader_material.set("shader_parameter/logo", load("res://sprites/logos/Clip {0}.png".format([away_team["logo"]])));
		
	for s in ["Stand", "Skate", "Block Puck", "Bump Player"]:
		var tex = load("res://sprites/goalie/" + s + ".png")
		if tex:
			home_goalie_textures[s] = tex # swap_colors_in_texture_multi(tex, home_team["head_color"], home_team["body_color"], home_team["foot_color"])
			away_goalie_textures[s] = tex # swap_colors_in_texture_multi(tex, away_team.get("away_head_color", away_team["head_color"]), away_team.get("away_body_color", away_team["body_color"]), away_team.get("away_foot_color", away_team["foot_color"]))


func _ensure_digit_images() -> void:
	if not digit_images.is_empty():
		return
	var img: Image = null
	var digits_tex: Texture2D = load("res://sprites/numbers/Digits.png")
	if digits_tex != null:
		img = digits_tex.get_image()
	if img == null:
		var fallback := Image.new()
		if fallback.load(ProjectSettings.globalize_path("res://sprites/numbers/Digits.png")) == OK:
			img = fallback
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var cell_w: int = int(img.get_width() / 10.0)
	var cell_h: int = img.get_height()
	if cell_w <= 0 or cell_h <= 0:
		return

	var cells: Dictionary = {}
	var rects: Dictionary = {}
	var common_top: int = cell_h
	var common_bottom: int = 0
	for d in range(10):
		# Digits.png cells are ordered 1, 2, 3, 4, 5, 6, 7, 8, 9, 0
		var cell_idx: int = 9 if d == 0 else d - 1
		var cell: Image = img.get_region(Rect2i(cell_idx * cell_w, 0, cell_w, cell_h))
		var used: Rect2i = cell.get_used_rect()
		cells[d] = cell
		rects[d] = used
		if used.size.x > 0 and used.size.y > 0:
			common_top = mini(common_top, used.position.y)
			common_bottom = maxi(common_bottom, used.position.y + used.size.y)

	var common_h: int = common_bottom - common_top
	if common_h <= 0:
		return

	for d in range(10):
		var cell: Image = cells[d]
		var used: Rect2i = rects[d]
		if used.size.x > 0 and used.size.y > 0:
			digit_images[d] = cell.get_region(Rect2i(used.position.x, common_top, used.size.x, common_h))


func get_number_texture(number: int) -> ImageTexture:
	var clamped: int = clampi(number, 1, 98)
	if number_textures.has(clamped):
		return number_textures[clamped]
	_ensure_digit_images()
	if digit_images.is_empty():
		return null

	var num_str: String = str(clamped)
	var glyphs: Array[Image] = []
	for i in range(num_str.length()):
		var d: int = int(num_str.substr(i, 1))
		if not digit_images.has(d):
			return null
		glyphs.append(digit_images[d])

	var digit_h: int = glyphs[0].get_height()
	var digit_scale: int = maxi(1, int(floor(16.0 / float(digit_h))))
	while digit_scale > 1:
		var scaled_w: int = 0
		for g in glyphs:
			scaled_w += g.get_width() * digit_scale
		if scaled_w + (glyphs.size() - 1) <= 32:
			break
		digit_scale -= 1

	var scaled_glyphs: Array[Image] = []
	var total_w: int = 0
	for g in glyphs:
		var s_img: Image = g.duplicate()
		if digit_scale != 1:
			s_img.resize(g.get_width() * digit_scale, g.get_height() * digit_scale, Image.INTERPOLATE_NEAREST)
		scaled_glyphs.append(s_img)
		total_w += s_img.get_width()

	var gap: int = 1 if (scaled_glyphs.size() > 1 and total_w + (scaled_glyphs.size() - 1) <= 32) else 0
	total_w += gap * (scaled_glyphs.size() - 1)
	var total_h: int = scaled_glyphs[0].get_height()

	var out: Image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var start_x: int = maxi(0, int(floor(float(32 - total_w) / 2.0)))
	var start_y: int = maxi(0, int(floor(float(32 - total_h) / 2.0)))
	var cx: int = start_x
	for s_img in scaled_glyphs:
		out.blit_rect(s_img, Rect2i(0, 0, s_img.get_width(), s_img.get_height()), Vector2i(cx, start_y))
		cx += s_img.get_width() + gap

	var tex: ImageTexture = ImageTexture.create_from_image(out)
	number_textures[clamped] = tex
	return tex


func apply_logo_offset(material: ShaderMaterial, anim_name: String, frame: int, flipped: bool) -> void:
	if material == null:
		return
	if texture_logo_offsets.has(anim_name) and not texture_logo_offsets[anim_name].is_empty():
		var frames = texture_logo_offsets[anim_name]
		var offset = frames[frame % frames.size()]
		material.set("shader_parameter/draw_logo", true)
		material.set("shader_parameter/draw_number", false)
		material.set("shader_parameter/logo_pos", Vector2(offset["x"] - (8 if not flipped else 16), offset["y"] - 8))
		material.set("shader_parameter/logo_offset_x", float(offset.get("offsetx", 0)) if not flipped else 0.0)
		material.set("shader_parameter/overlay_rotation", float(offset.get("rotation", 0.0)))
		material.set("shader_parameter/overlay_flip_x", false)
	elif texture_number_offsets.has(anim_name) and not texture_number_offsets[anim_name].is_empty():
		var frames = texture_number_offsets[anim_name]
		var offset = frames[frame % frames.size()]
		var offset_x: float = float(offset.get("offsetx", 0))
		var pos_x_shift: float = 16.0 if (flipped and offset_x != 0.0) else 8.0
		material.set("shader_parameter/draw_logo", false)
		material.set("shader_parameter/draw_number", true)
		material.set("shader_parameter/logo_pos", Vector2(offset["x"] - pos_x_shift, offset["y"] - 8))
		material.set("shader_parameter/logo_offset_x", offset_x if not flipped else 0.0)
		material.set("shader_parameter/overlay_rotation", float(offset.get("rotation", 0.0)))
		material.set("shader_parameter/overlay_flip_x", flipped)
	else:
		material.set("shader_parameter/draw_logo", false)
		material.set("shader_parameter/draw_number", false)
		material.set("shader_parameter/overlay_rotation", 0.0)
		material.set("shader_parameter/overlay_flip_x", false)


func _physics_process(_delta: float) -> void:
	ticks += 1

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if manager != null and is_instance_valid(manager):
			if manager.has_method("toggle_pause"):
				manager.toggle_pause()
				get_viewport().set_input_as_handled()
			return
		var current_scene := get_tree().current_scene
		if current_scene != null and current_scene.scene_file_path != "res://menu/main_menu.tscn":
			get_tree().change_scene_to_file("res://menu/main_menu.tscn")
	elif event is InputEventJoypadButton and event.pressed and not event.is_echo() and event.button_index == JOY_BUTTON_START:
		if manager != null and is_instance_valid(manager):
			var can_pause: bool = manager.is_practice
			if not can_pause and manager.anim_manager != null:
				var ph: int = manager.anim_manager.current_phase
				if ph == AnimationManager.Phase.PLAYING or ph == AnimationManager.Phase.FACE_OFF or ph == AnimationManager.Phase.FIGHT or ph == AnimationManager.Phase.SHOOTOUT_ACTIVE:
					can_pause = true
			if can_pause and manager.has_method("toggle_pause"):
				manager.toggle_pause()
				get_viewport().set_input_as_handled()

func get_closest_node(from_position, group_name: String) -> Node:
	var nodes = get_tree().get_nodes_in_group(group_name)
	if nodes.is_empty():
		return null
	var closest_node: Node = null
	var min_distance: float = INF
	if from_position is Vector3:
		for node in nodes:
			if node is Node3D:
				var distance: float = from_position.distance_squared_to(node.global_position)
				if distance < min_distance:
					min_distance = distance
					closest_node = node
	else:
		for node in nodes:
			if node is Node2D:
				var distance: float = from_position.distance_squared_to(node.global_position)
				if distance < min_distance:
					min_distance = distance
					closest_node = node
	return closest_node

func get_effective_match_mode() -> int:
	if Season.season_on:
		return MatchMode.MODE_5V5
	return clampi(match_mode, 0, MATCH_MODE_LABELS.size() - 1)

func get_match_mode_name(mode: int = -1) -> String:
	var m: int = get_effective_match_mode() if mode < 0 else clampi(mode, 0, MATCH_MODE_LABELS.size() - 1)
	return MATCH_MODE_LABELS[m]

func get_mode_skaters_per_team(mode: int = -1) -> int:
	var m: int = get_effective_match_mode() if mode < 0 else clampi(mode, 0, MATCH_MODE_LABELS.size() - 1)
	match m:
		MatchMode.MODE_3V3:
			return 3
		MatchMode.MODE_4V4:
			return 4
		_:
			return 5

func get_mode_puck_count(mode: int = -1) -> int:
	var m: int = get_effective_match_mode() if mode < 0 else clampi(mode, 0, MATCH_MODE_LABELS.size() - 1)
	return 2 if m == MatchMode.MODE_5V5_2_PUCKS else 1

func is_shootout_only_mode(mode: int = -1) -> bool:
	var m: int = get_effective_match_mode() if mode < 0 else clampi(mode, 0, MATCH_MODE_LABELS.size() - 1)
	return m == MatchMode.MODE_SHOOTOUT

func get_closest_active_puck(from_position: Vector3) -> Puck:
	var nodes := get_tree().get_nodes_in_group("pucks")
	var best_live: Puck = null
	var best_live_dist: float = INF
	var best_vis: Puck = null
	var best_vis_dist: float = INF
	var best_any: Puck = null
	var best_any_dist: float = INF
	for node in nodes:
		if not (node is Puck):
			continue
		var p: Puck = node as Puck
		var d: float = from_position.distance_squared_to(p.global_position)
		if d < best_any_dist:
			best_any_dist = d
			best_any = p
		if p.visible:
			if d < best_vis_dist:
				best_vis_dist = d
				best_vis = p
			if not p.freeze and p.colidable and d < best_live_dist:
				best_live_dist = d
				best_live = p
	if best_live != null:
		return best_live
	if best_vis != null:
		return best_vis
	return best_any

func get_team_colors(team_index: int, is_home: bool) -> Dictionary:
	var idx: int = clampi(team_index, 0, StatBook.TEAMS.size() - 1)
	var td: Dictionary = StatBook.TEAMS[idx]
	if is_home:
		return {
			"helmet": td["head_color"],
			"jersey": td["body_color"],
			"sleeve": td["body_color"],
			"pants": td["foot_color"],
		}
	return {
		"helmet": td.get("away_head_color", td["head_color"]),
		"jersey": td.get("away_body_color", td["body_color"]),
		"sleeve": td["body_color"],
		"pants": td.get("away_foot_color", td["foot_color"]),
	}

func get_team_logo_texture(team_index: int) -> Texture2D:
	var idx: int = clampi(team_index, 0, StatBook.TEAMS.size() - 1)
	var logo_id = StatBook.TEAMS[idx].get("logo", 1)
	return load("res://sprites/logos/Clip {0}.png".format([logo_id]))

func swap_colors_in_texture_referee(tex: Texture2D) -> ImageTexture:
	var img: Image = tex.get_image().duplicate()
	for x in range(img.get_width()):
		for y in range(img.get_height()):
			var current_color = img.get_pixel(x, y)
			if current_color.is_equal_approx(shirt_color) or current_color.is_equal_approx(helmet_color) or current_color.is_equal_approx(skate_color):
				var to_col = Color(0.01, 0.01, 0.01)
				if int(x / 6.0) % 2 == 0 and y > 95 and y < 120:
					to_col = Color.LIGHT_GRAY
				img.set_pixel(x, y, to_col)
	return ImageTexture.create_from_image(img)

func swap_colors_in_texture(tex: Texture2D, to_col: Color) -> ImageTexture:
	return swap_colors_in_texture_multi(tex, to_col.darkened(0.3), to_col, to_col.darkened(0.6))

func swap_colors_in_texture_multi(tex: Texture2D, head: Color, body: Color, foot: Color) -> ImageTexture:
	return swap_color_in_texture(
		swap_color_in_texture(
			swap_color_in_texture(
				tex, shirt_color, body
			), helmet_color, head
		), skate_color, foot
	)
func swap_color_in_texture(tex: Texture2D, from_col: Color, to_col: Color) -> ImageTexture:
	# Convert Texture2D to an Image you can edit
	var img: Image = tex.get_image().duplicate()
	#img.lock() # Required for fast pixel manipulation in some contexts
	 # Loop through every pixel coordinates (x, y)
	for x in range(img.get_width()):
		for y in range(img.get_height()):
			var current_color = img.get_pixel(x, y)
			# Optional: add a small tolerance check if dealing with compressed/anti-aliased art
			if current_color.is_equal_approx(from_col):
				img.set_pixel(x, y, to_col)
	#img.unlock()
	# Create a new ImageTexture from the modified Image
	return ImageTexture.create_from_image(img)

func play_sound_at(sound: String, place = Vector3.ZERO, twang: bool = true) -> void:
	if not sounds.has(sound):
		return
	if sfx_volume <= 0.001:
		return
	var player_node: AudioStreamPlayer2D = sounds[sound]
	var atten: float = 1.0
	if place is Vector3:
		var cam3d: Camera3D = get_viewport().get_camera_3d()
		if cam3d != null:
			var dist: float = cam3d.global_position.distance_to(place)
			atten = clampf(1.0 - maxf(0.0, dist - 8.0) / 55.0, 0.25, 1.0)
		player_node.global_position = get_viewport().get_visible_rect().size * 0.5
	elif place is Vector2:
		player_node.global_position = place
	player_node.volume_db = linear_to_db(clampf(sfx_volume * atten, 0.001, 1.0))
	if twang:
		player_node.pitch_scale = randf_range(0.9, 1.1)
	else:
		player_node.pitch_scale = 1.0
	player_node.play()

func clear_match_stats() -> void:
	scorer_stats.clear()
	assist_stats.clear()
	shot_stats.clear()
	faceoff_won_stats.clear()
	penalty_stats.clear()
	check_stats.clear()
	hit_stats.clear()
	down_stats.clear()
	skater_match_stats.clear()
	match_goals.clear()
	match_home_score = 0
	match_away_score = 0
	match_ended_in = ""
	match_shootout_home = 0
	match_shootout_away = 0

func get_skater_stat_key(team_index: int, number: int) -> String:
	return "%d:%d" % [team_index, number]

func record_skater_stat(team_index: int, home_team: bool, number: int, skater_name: String, stat_key: String, amount: int = 1) -> void:
	if team_index < 0 or number <= 0:
		return
	var key: String = get_skater_stat_key(team_index, number)
	if not skater_match_stats.has(key):
		skater_match_stats[key] = {
			"team_index": team_index,
			"home_team": home_team,
			"number": number,
			"name": skater_name if skater_name != "" else ("Skater #%d" % number),
			"goals": 0,
			"assists": 0,
			"shots": 0,
			"hits": 0,
			"downs": 0,
			"penalties": 0,
			"fights_won": 0,
			"saves": 0,
		}
	var entry: Dictionary = skater_match_stats[key]
	if skater_name != "":
		entry["name"] = skater_name
	entry[stat_key] = int(entry.get(stat_key, 0)) + amount

func record_goal(goal_data: Dictionary) -> void:
	match_goals.append(goal_data)

func get_player_color_from_label(player_label: String) -> Color:
	if player_label == "Player" or player_label == "Player 1":
		return player_colors[0] if player_colors.size() > 0 else Color(0, 0, 0, 0)
	if player_label.begins_with("Player"):
		var suffix: String = player_label.trim_prefix("Player").strip_edges()
		if suffix.is_valid_int():
			var idx: int = int(suffix) - 1
			if idx >= 0 and idx < player_colors.size():
				return player_colors[idx]
	return Color(0, 0, 0, 0)

func get_controller_color(info: Dictionary) -> Color:
	if info.is_empty():
		return Color(0, 0, 0, 0)
	var raw_color = info.get("player_color", null)
	if raw_color is Color and raw_color.a > 0.0:
		return raw_color
	if info.has("player_index"):
		var idx: int = int(info["player_index"])
		if idx >= 0 and idx < player_colors.size():
			return player_colors[idx]
	var label: String = str(info.get("player_label", ""))
	if label != "":
		return get_player_color_from_label(label)
	return Color(0, 0, 0, 0)

func _create_underlined_text_segment(
	text: String,
	underline_color: Color,
	font_size: int,
	text_color: Color,
	underline_height: int = 3
) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", text_color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(lbl)

	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, underline_height)
	line.color = underline_color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)

	return box

func populate_goal_sub_row(
	container: HBoxContainer,
	scorer_info: Dictionary,
	assist_info: Dictionary,
	font_size: int = 20,
	text_color: Color = Color(0.95, 0.96, 1.0),
	underline_height: int = 4
) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

	var no_underline := Color(0, 0, 0, 0)

	var scorer_str: String = "Team Goal"
	var scorer_color: Color = no_underline
	if not scorer_info.is_empty():
		var snum: int = int(scorer_info.get("number", 0))
		var sname: String = str(scorer_info.get("name", ""))
		if sname != "":
			scorer_str = "#%d %s" % [snum, sname] if snum > 0 else sname
			scorer_color = get_controller_color(scorer_info)
		elif snum > 0:
			scorer_str = "#%d" % snum
			scorer_color = get_controller_color(scorer_info)

	container.add_child(_create_underlined_text_segment(scorer_str, scorer_color, font_size, text_color, underline_height))
	container.add_child(_create_underlined_text_segment("   |   ", no_underline, font_size, text_color, underline_height))

	var has_assist: bool = false
	var assist_name_str: String = ""
	var assist_color: Color = no_underline
	if not assist_info.is_empty():
		var anum: int = int(assist_info.get("number", 0))
		var aname: String = str(assist_info.get("name", ""))
		if aname != "":
			assist_name_str = "#%d %s" % [anum, aname] if anum > 0 else aname
			assist_color = get_controller_color(assist_info)
			has_assist = true

	if has_assist:
		container.add_child(_create_underlined_text_segment("Assist: ", no_underline, font_size, text_color, underline_height))
		container.add_child(_create_underlined_text_segment(assist_name_str, assist_color, font_size, text_color, underline_height))
	else:
		container.add_child(_create_underlined_text_segment("Unassisted", no_underline, font_size, text_color, underline_height))

func format_goal_title(team_name: String, tag: String = "") -> String:
	return ("GOAL! %s  —  %s" % [team_name, tag]) if tag != "" else ("GOAL! %s" % team_name)

func get_goal_team_color(team_index: int, team_home: bool) -> Color:
	if team_index < 0 or team_index >= StatBook.TEAMS.size():
		return Color.GOLD
	var team_data: Dictionary = StatBook.TEAMS[team_index]
	return team_data["body_color"] if team_home else team_data.get("away_foot_color", team_data["body_color"])

func create_goal_summary_card(goal_data: Dictionary) -> PanelContainer:
	var team_home: bool = bool(goal_data.get("team_home", true))
	var team_idx: int = int(goal_data.get("team_index", home_team_index if team_home else away_team_index))
	var team_name: String = str(StatBook.TEAMS[team_idx]["name"]) if (team_idx >= 0 and team_idx < StatBook.TEAMS.size()) else "Team"
	var team_col: Color = get_goal_team_color(team_idx, team_home)
	var tag: String = str(goal_data.get("tag", ""))
	var scorer_info: Dictionary = goal_data.get("scorer_info", {})
	var assist_info: Dictionary = goal_data.get("assist_info", {})
	var period_label: String = str(goal_data.get("period_label", ""))
	var clock_str: String = str(goal_data.get("clock", ""))
	var h_score: int = int(goal_data.get("home_score", 0))
	var a_score: int = int(goal_data.get("away_score", 0))

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.14, 0.92)
	style.border_color = Color(0.92, 0.92, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(10, 44)
	accent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent.color = team_col
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(accent)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(vbox)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_row)

	var title_lbl := Label.new()
	title_lbl.text = format_goal_title(team_name, tag)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.25))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title_lbl)

	if period_label != "" or clock_str != "":
		var meta_lbl := Label.new()
		var time_part: String = ("%s %s" % [period_label, clock_str]).strip_edges()
		meta_lbl.text = "%s  (%d-%d)" % [time_part, h_score, a_score]
		meta_lbl.add_theme_font_size_override("font_size", 16)
		meta_lbl.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(meta_lbl)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 0)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	populate_goal_sub_row(sub_row, scorer_info, assist_info, 16, Color(0.95, 0.96, 1.0), 3)
	vbox.add_child(sub_row)

	return panel

func _ensure_onscreen_controls_built() -> void:
	if get_node_or_null("Holder") != null:
		return
	var joy := VirtualJoystick.new()
	joy.name = "Joy"
	joy.action_left = &"skate_left"
	joy.action_right = &"skate_right"
	joy.action_up = &"skate_up"
	joy.action_down = &"skate_down"
	joy.joystick_mode = VirtualJoystick.JOYSTICK_DYNAMIC
	joy.visibility_mode = VirtualJoystick.VISIBILITY_ALWAYS
	joy.joystick_size = 150.0
	joy.tip_size = 60.0
	joy.deadzone_ratio = 0.2
	joy.custom_minimum_size = Vector2(100, 100)
	joy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 150)

	var holder := Control.new()
	holder.name = "Holder"
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 50)

	var btn_specs := [
		[&"swap", "res://sprites/swap-button.svg", Vector2(-100, -300)],
		[&"shoot", "res://sprites/shoot-button.svg", Vector2(-100, -100)],
		[&"check", "res://sprites/slash-button.svg", Vector2(-175, -200)],
		[&"pass", "res://sprites/pass-button.svg", Vector2(-25, -200)],
		[&"grab", "res://sprites/grab-button.svg", Vector2(-25, -300)],
		[&"sprint", "res://sprites/red-button.svg", Vector2(-175, -300)],
	]
	for spec in btn_specs:
		var btn := TouchScreenButton.new()
		btn.action = spec[0]
		btn.texture_normal = load(spec[1])
		btn.position = spec[2]
		btn.scale = Vector2.ONE * (128.0 / 320.0)
		holder.add_child(btn)

	var back_holder := Control.new()
	back_holder.name = "BackHolder"
	back_holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 50)
	var back_btn := TouchScreenButton.new()
	back_btn.action = &"ui_cancel"
	back_btn.texture_normal = load("res://sprites/red-button.svg")
	back_btn.position = Vector2(20, 20)
	back_btn.scale = Vector2.ONE * (128.0 / 320.0)
	back_holder.add_child(back_btn)

	add_child(holder)
	add_child(back_holder)
	add_child(joy)

func set_onscreen_controls_visible(enabled: bool) -> void:
	use_onscreen_controls = enabled
	if enabled:
		_ensure_onscreen_controls_built()
	for node_name in ["Holder", "BackHolder", "Joy"]:
		var n := get_node_or_null(node_name)
		if n != null and n is CanvasItem:
			n.visible = enabled
	save_settings()

func _default_kb_bindings(device_id: int) -> Dictionary:
	return DEFAULT_KB2_BINDINGS.duplicate(true) if device_id == DEVICE_KEYBOARD_2 else DEFAULT_KB1_BINDINGS.duplicate(true)


func _default_joy_bindings() -> Dictionary:
	return DEFAULT_JOYPAD_BINDINGS.duplicate(true)


func is_keyboard_device(device_id: int) -> bool:
	return device_id == DEVICE_KEYBOARD_1 or device_id == DEVICE_KEYBOARD_2


func get_keyboard_bindings(device_id: int) -> Dictionary:
	var key_id: int = DEVICE_KEYBOARD_2 if device_id == DEVICE_KEYBOARD_2 else DEVICE_KEYBOARD_1
	if not keyboard_bindings.has(key_id) or not (keyboard_bindings[key_id] is Dictionary):
		keyboard_bindings[key_id] = _default_kb_bindings(key_id)
	var kb: Dictionary = keyboard_bindings[key_id]
	var defaults: Dictionary = _default_kb_bindings(key_id)
	for act in KEYBOARD_ACTIONS:
		if not kb.has(act) or int(kb[act]) <= 0:
			kb[act] = defaults[act]
	return kb


func get_joypad_bindings(device_id: int) -> Dictionary:
	if device_id < 0:
		return _default_joy_bindings()
	if not joypad_bindings.has(device_id) or not (joypad_bindings[device_id] is Dictionary):
		joypad_bindings[device_id] = _default_joy_bindings()
	var jmap: Dictionary = joypad_bindings[device_id]
	var defaults: Dictionary = _default_joy_bindings()
	for act in GAMEPAD_ACTIONS:
		if not jmap.has(act) or not (jmap[act] is Dictionary):
			jmap[act] = defaults[act].duplicate(true)
		else:
			var b: Dictionary = jmap[act]
			var btype: String = str(b.get("type", "button"))
			if (btype != "button" and btype != "axis") or not b.has("code"):
				jmap[act] = defaults[act].duplicate(true)
	return jmap


func apply_keyboard1_bindings_to_input_map() -> void:
	var kb: Dictionary = get_keyboard_bindings(DEVICE_KEYBOARD_1)
	for action in KEYBOARD_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var existing := InputMap.action_get_events(action)
		for ev in existing:
			if ev is InputEventKey:
				InputMap.action_erase_event(action, ev)
		var keycode: int = int(kb.get(action, DEFAULT_KB1_BINDINGS[action]))
		if keycode > 0:
			var new_ev := InputEventKey.new()
			new_ev.physical_keycode = keycode as Key
			InputMap.action_add_event(action, new_ev)


func set_keyboard_binding(device_id: int, action: String, keycode: int) -> Dictionary:
	if not KEYBOARD_ACTIONS.has(action) or keycode <= 0 or keycode == KEY_ESCAPE:
		return {"changed": false, "swapped_action": ""}
	var kb: Dictionary = get_keyboard_bindings(device_id)
	var old_code: int = int(kb.get(action, 0))
	var swapped_action: String = ""
	for other_act in KEYBOARD_ACTIONS:
		if other_act != action and int(kb.get(other_act, 0)) == keycode:
			kb[other_act] = old_code
			swapped_action = other_act
			break
	kb[action] = keycode
	if device_id == DEVICE_KEYBOARD_1:
		apply_keyboard1_bindings_to_input_map()
	save_settings()
	return {"changed": true, "swapped_action": swapped_action}


func _joy_bindings_equal(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("type", "")) == str(b.get("type", "")) and int(a.get("code", -1)) == int(b.get("code", -2))


func set_joypad_binding(device_id: int, action: String, binding: Dictionary) -> Dictionary:
	if device_id < 0 or not GAMEPAD_ACTIONS.has(action):
		return {"changed": false, "swapped_action": ""}
	var btype: String = str(binding.get("type", "button"))
	var code: int = int(binding.get("code", -1))
	if btype == "button" and (code < 0 or code == JOY_BUTTON_START or code == JOY_BUTTON_GUIDE):
		return {"changed": false, "swapped_action": ""}
	if btype == "axis" and code != JOY_AXIS_TRIGGER_LEFT and code != JOY_AXIS_TRIGGER_RIGHT:
		return {"changed": false, "swapped_action": ""}
	var clean_binding := {"type": btype, "code": code}
	var jmap: Dictionary = get_joypad_bindings(device_id)
	var old_binding: Dictionary = (jmap.get(action, DEFAULT_JOYPAD_BINDINGS[action]) as Dictionary).duplicate(true)
	var swapped_action: String = ""
	for other_act in GAMEPAD_ACTIONS:
		if other_act != action and _joy_bindings_equal(jmap.get(other_act, {}), clean_binding):
			jmap[other_act] = old_binding
			swapped_action = other_act
			break
	jmap[action] = clean_binding
	save_settings()
	return {"changed": true, "swapped_action": swapped_action}


func reset_device_bindings(device_id: int) -> void:
	if is_keyboard_device(device_id):
		var key_id: int = DEVICE_KEYBOARD_2 if device_id == DEVICE_KEYBOARD_2 else DEVICE_KEYBOARD_1
		keyboard_bindings[key_id] = _default_kb_bindings(key_id)
		if key_id == DEVICE_KEYBOARD_1:
			apply_keyboard1_bindings_to_input_map()
	elif device_id >= 0:
		joypad_bindings[device_id] = _default_joy_bindings()
	save_settings()


func has_custom_bindings(device_id: int) -> bool:
	if is_keyboard_device(device_id):
		var kb: Dictionary = get_keyboard_bindings(device_id)
		var defaults: Dictionary = _default_kb_bindings(device_id)
		for act in KEYBOARD_ACTIONS:
			if int(kb.get(act, 0)) != int(defaults[act]):
				return true
		return false
	elif device_id >= 0:
		var jmap: Dictionary = get_joypad_bindings(device_id)
		for act in GAMEPAD_ACTIONS:
			if not _joy_bindings_equal(jmap.get(act, {}), DEFAULT_JOYPAD_BINDINGS[act]):
				return true
		return false
	return false


func is_joy_binding_pressed(device_id: int, binding: Dictionary) -> bool:
	if device_id < 0 or binding.is_empty():
		return false
	var btype: String = str(binding.get("type", "button"))
	var code: int = int(binding.get("code", -1))
	if btype == "axis":
		return Input.get_joy_axis(device_id, code as JoyAxis) > 0.45
	return code >= 0 and Input.is_joy_button_pressed(device_id, code as JoyButton)


func is_joy_dpad_bound(device_id: int, button_index: int) -> bool:
	if device_id < 0:
		return false
	var jmap: Dictionary = get_joypad_bindings(device_id)
	for act in GAMEPAD_ACTIONS:
		var b: Dictionary = jmap.get(act, {})
		if str(b.get("type", "")) == "button" and int(b.get("code", -1)) == button_index:
			return true
	return false


func is_keyboard_action_event(device_id: int, event: InputEvent, actions: Array[String] = GAMEPAD_ACTIONS) -> bool:
	if not (event is InputEventKey) or not event.pressed or event.is_echo():
		return false
	var ev_code: int = int(event.physical_keycode) if event.physical_keycode != 0 else int(event.keycode)
	var kb: Dictionary = get_keyboard_bindings(device_id)
	for act in actions:
		if int(kb.get(act, 0)) == ev_code:
			return true
	return false


func is_joy_any_action_pressed(device_id: int) -> bool:
	if device_id < 0:
		return false
	var jmap: Dictionary = get_joypad_bindings(device_id)
	for act in GAMEPAD_ACTIONS:
		if is_joy_binding_pressed(device_id, jmap.get(act, {})):
			return true
	for fallback_btn in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]:
		if Input.is_joy_button_pressed(device_id, fallback_btn):
			return true
	return false


func format_key_name(keycode: int) -> String:
	match keycode:
		KEY_SPACE: return "Space"
		KEY_SHIFT: return "Shift"
		KEY_CTRL: return "Ctrl"
		KEY_ALT: return "Alt"
		KEY_ENTER: return "Enter"
		KEY_KP_ENTER: return "Num Enter"
		KEY_TAB: return "Tab"
		KEY_BACKSPACE: return "Backspace"
		KEY_DELETE: return "Del"
		KEY_UP: return "Up"
		KEY_DOWN: return "Down"
		KEY_LEFT: return "Left"
		KEY_RIGHT: return "Right"
		KEY_SLASH: return "/"
		KEY_PERIOD: return "."
		KEY_COMMA: return ","
		KEY_SEMICOLON: return ";"
		KEY_APOSTROPHE: return "'"
		KEY_BRACKETLEFT: return "["
		KEY_BRACKETRIGHT: return "]"
		KEY_BACKSLASH: return "\\"
		KEY_MINUS: return "-"
		KEY_EQUAL: return "="
		KEY_QUOTELEFT: return "`"
		_:
			var s: String = OS.get_keycode_string(keycode as Key)
			return s if s != "" else ("Key %d" % keycode)


func format_joy_binding(binding: Dictionary) -> String:
	var btype: String = str(binding.get("type", "button"))
	var code: int = int(binding.get("code", -1))
	if btype == "axis":
		if code == JOY_AXIS_TRIGGER_LEFT:
			return "LT"
		if code == JOY_AXIS_TRIGGER_RIGHT:
			return "RT"
		return "Axis %d" % code
	match code:
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_LEFT_SHOULDER: return "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB"
		JOY_BUTTON_LEFT_STICK: return "L3"
		JOY_BUTTON_RIGHT_STICK: return "R3"
		JOY_BUTTON_BACK: return "Select"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_DPAD_UP: return "D-Up"
		JOY_BUTTON_DPAD_DOWN: return "D-Down"
		JOY_BUTTON_DPAD_LEFT: return "D-Left"
		JOY_BUTTON_DPAD_RIGHT: return "D-Right"
		JOY_BUTTON_MISC1: return "Misc"
		JOY_BUTTON_PADDLE1: return "P1"
		JOY_BUTTON_PADDLE2: return "P2"
		JOY_BUTTON_PADDLE3: return "P3"
		JOY_BUTTON_PADDLE4: return "P4"
		JOY_BUTTON_TOUCHPAD: return "Touchpad"
		_:
			return "Btn %d" % code


func format_device_binding(device_id: int, action: String) -> String:
	if is_keyboard_device(device_id):
		var kb: Dictionary = get_keyboard_bindings(device_id)
		return format_key_name(int(kb.get(action, 0)))
	var jmap: Dictionary = get_joypad_bindings(device_id)
	return format_joy_binding(jmap.get(action, {}))


func get_device_display_name(device_id: int) -> String:
	if device_id == DEVICE_KEYBOARD_1:
		return "Keyboard 1" if player_devices.has(DEVICE_KEYBOARD_2) else "Keyboard"
	if device_id == DEVICE_KEYBOARD_2:
		return "Keyboard 2"
	var raw_name: String = Input.get_joy_name(device_id).strip_edges()
	if raw_name == "":
		return "Gamepad %d" % (device_id + 1)
	if raw_name.length() > 18:
		raw_name = raw_name.substr(0, 17).strip_edges() + "…"
	return "Pad %d (%s)" % [device_id + 1, raw_name]


func get_device_auto_stick(device_id: int) -> int:
	var raw = device_auto_stick.get(device_id, AutoStickMode.OFF)
	if raw is bool:
		return AutoStickMode.ON_ALWAYS if raw else AutoStickMode.OFF
	return clampi(int(raw), AutoStickMode.OFF, AutoStickMode.ON_FOR_OFFENSE)


func set_device_auto_stick(device_id: int, mode: int) -> void:
	device_auto_stick[device_id] = clampi(mode, AutoStickMode.OFF, AutoStickMode.ON_FOR_OFFENSE)
	save_settings()


func get_player_auto_stick_mode(player_index: int, device_id: int = -1) -> int:
	if player_index >= 0 and player_index < player_auto_stick.size():
		return clampi(int(player_auto_stick[player_index]), AutoStickMode.OFF, AutoStickMode.ON_FOR_OFFENSE)
	if device_id != -1:
		return get_device_auto_stick(device_id)
	return AutoStickMode.OFF


func is_player_auto_stick(player_index: int, device_id: int = -1) -> bool:
	return get_player_auto_stick_mode(player_index, device_id) != AutoStickMode.OFF


func get_controls_summary_short(device_id: int, auto_stick_mode: int = AutoStickMode.OFF) -> String:
	var sh: String = format_device_binding(device_id, "shoot")
	var pa: String = format_device_binding(device_id, "pass")
	var ch: String = format_device_binding(device_id, "check")
	if is_keyboard_device(device_id):
		var mv: String = "%s%s%s%s" % [
			format_device_binding(device_id, "skate_up"),
			format_device_binding(device_id, "skate_left"),
			format_device_binding(device_id, "skate_down"),
			format_device_binding(device_id, "skate_right"),
		]
		if mv.length() > 6:
			mv = "%s/%s/%s/%s" % [
				format_device_binding(device_id, "skate_up"),
				format_device_binding(device_id, "skate_left"),
				format_device_binding(device_id, "skate_down"),
				format_device_binding(device_id, "skate_right"),
			]
		if auto_stick_mode == AutoStickMode.ON_ALWAYS:
			return "Move/Aim:%s  Shoot:%s (Hold)  Pass:%s  Check:%s" % [mv, sh, pa, ch]
		if auto_stick_mode == AutoStickMode.ON_FOR_OFFENSE:
			return "Move:%s  Def:Mouse  Off:Shoot %s / Pass %s" % [mv, sh, pa]
		return "Move:%s  Stick:Mouse  Lift:LMB  Loft:RMB/%s  Check:%s" % [mv, sh, ch]
	if auto_stick_mode == AutoStickMode.ON_ALWAYS:
		return "Move/Aim:L-Stick  Shoot:%s (Hold)  Pass:%s  Check:%s" % [sh, pa, ch]
	if auto_stick_mode == AutoStickMode.ON_FOR_OFFENSE:
		return "Move:L-Stick  Def:R-Stick  Off:Shoot %s / Pass %s" % [sh, pa]
	return "Move:L-Stick  Stick:R-Stick  Lift:LT  Loft:RT/%s  Check:%s" % [sh, ch]


func get_pause_controls_text() -> String:
	var kb_up: String = format_device_binding(DEVICE_KEYBOARD_1, "skate_up")
	var kb_lt: String = format_device_binding(DEVICE_KEYBOARD_1, "skate_left")
	var kb_dn: String = format_device_binding(DEVICE_KEYBOARD_1, "skate_down")
	var kb_rt: String = format_device_binding(DEVICE_KEYBOARD_1, "skate_right")
	var kb_move: String = "%s%s%s%s" % [kb_up, kb_lt, kb_dn, kb_rt]
	if kb_move.length() > 5:
		kb_move = "%s/%s/%s/%s" % [kb_up, kb_lt, kb_dn, kb_rt]
	var pad_id: int = 0
	for dev in player_devices:
		if dev >= 0:
			pad_id = dev
			break
	var any_auto_always: bool = false
	var any_auto_offense: bool = false
	var any_manual_only: bool = false
	if manager != null and manager.has_method("get_active_players"):
		for p in manager.get_active_players():
			var mode: int = p.get_auto_stick_mode() if p.has_method("get_auto_stick_mode") else (AutoStickMode.ON_ALWAYS if (p.has_method("is_auto_stick_enabled") and p.is_auto_stick_enabled()) else AutoStickMode.OFF)
			if mode == AutoStickMode.ON_ALWAYS:
				any_auto_always = true
			elif mode == AutoStickMode.ON_FOR_OFFENSE:
				any_auto_offense = true
			else:
				any_manual_only = true
	if not any_auto_always and not any_auto_offense and not any_manual_only:
		any_manual_only = true

	var stick_lines: String = ""
	if any_auto_always and not any_auto_offense and not any_manual_only:
		stick_lines = (
			"AUTO-STICK CONTROLS (Keyboard / Gamepad)\n"
			+ "Skate & Aim: %s / L-Stick  |  Hold Shoot (%s / %s): Aim & Charge, Release to Fire\n" % [
				kb_move,
				format_device_binding(DEVICE_KEYBOARD_1, "shoot"), format_device_binding(pad_id, "shoot"),
			]
			+ "Pass / Call for Pass: %s / %s  |  Camera: MMB Drag & C\n" % [
				format_device_binding(DEVICE_KEYBOARD_1, "pass"), format_device_binding(pad_id, "pass"),
			]
		)
	else:
		stick_lines = (
			"3D STICK CONTROLS (Keyboard+Mouse / Gamepad)\n"
			+ "Skate: %s / L-Stick  |  Manual Stick: Mouse / R-Stick  |  Lift: LMB / LT  |  Loft: RMB or %s / RT or %s\n" % [
				kb_move,
				format_device_binding(DEVICE_KEYBOARD_1, "shoot"), format_device_binding(pad_id, "shoot"),
			]
		)
		if any_auto_offense and not any_auto_always:
			stick_lines += "Auto-Stick (Offense): Manual stick until puck control; with puck hold %s / %s to Shoot  |  %s / %s to Pass\n" % [
				format_device_binding(DEVICE_KEYBOARD_1, "shoot"), format_device_binding(pad_id, "shoot"),
				format_device_binding(DEVICE_KEYBOARD_1, "pass"), format_device_binding(pad_id, "pass"),
			]
		elif any_auto_always or any_auto_offense:
			stick_lines += "Auto-Stick Mode: Hold %s / %s to Aim & Shoot  |  %s / %s to Pass\n" % [
				format_device_binding(DEVICE_KEYBOARD_1, "shoot"), format_device_binding(pad_id, "shoot"),
				format_device_binding(DEVICE_KEYBOARD_1, "pass"), format_device_binding(pad_id, "pass"),
			]

	return (
		stick_lines
		+ "Check: %s / %s  |  Grab: %s / %s  |  Sprint: %s / %s  |  Swap: %s / %s  |  Pass/Call: %s / %s\n" % [
			format_device_binding(DEVICE_KEYBOARD_1, "check"), format_device_binding(pad_id, "check"),
			format_device_binding(DEVICE_KEYBOARD_1, "grab"), format_device_binding(pad_id, "grab"),
			format_device_binding(DEVICE_KEYBOARD_1, "sprint"), format_device_binding(pad_id, "sprint"),
			format_device_binding(DEVICE_KEYBOARD_1, "swap"), format_device_binding(pad_id, "swap"),
			format_device_binding(DEVICE_KEYBOARD_1, "pass"), format_device_binding(pad_id, "pass"),
		]
		+ "Fight: Check=Jab, Shoot=Cross, Pass=Uppercut, Grab/Sprint=Block"
	)


func get_fight_hint_text() -> String:
	var pad_id: int = 0
	for dev in player_devices:
		if dev >= 0:
			pad_id = dev
			break
	return "MOVE: Skate/L-Stick  |  JAB: %s/%s  |  CROSS: %s/%s  |  UPPERCUT: %s/%s  |  BLOCK: %s/%s or %s/%s" % [
		format_device_binding(DEVICE_KEYBOARD_1, "check"), format_device_binding(pad_id, "check"),
		format_device_binding(DEVICE_KEYBOARD_1, "shoot"), format_device_binding(pad_id, "shoot"),
		format_device_binding(DEVICE_KEYBOARD_1, "pass"), format_device_binding(pad_id, "pass"),
		format_device_binding(DEVICE_KEYBOARD_1, "grab"), format_device_binding(pad_id, "grab"),
		format_device_binding(DEVICE_KEYBOARD_1, "sprint"), format_device_binding(pad_id, "sprint"),
	]


func load_settings() -> void:
	keyboard_bindings = {
		DEVICE_KEYBOARD_1: _default_kb_bindings(DEVICE_KEYBOARD_1),
		DEVICE_KEYBOARD_2: _default_kb_bindings(DEVICE_KEYBOARD_2),
	}
	joypad_bindings = {}
	device_auto_stick = {}
	var config = ConfigFile.new()
	var err = config.load(save_path)
	if err == OK:
		use_onscreen_controls = config.get_value(
			"Settings", "use_onscreen_controls", DisplayServer.is_touchscreen_available()
		)
		home_team_index = config.get_value("Settings", "home_team_index", 0)
		away_team_index = config.get_value("Settings", "away_team_index", 1)
		sfx_volume = clampf(float(config.get_value("Settings", "sfx_volume", 1.0)), 0.0, 1.0)
		ot_mode = clampi(int(config.get_value("Settings", "ot_mode", 2)), 0, 2)
		match_mode = clampi(int(config.get_value("Settings", "match_mode", MatchMode.MODE_5V5)), 0, MATCH_MODE_LABELS.size() - 1)
		if config.has_section("Controls"):
			for key in config.get_section_keys("Controls"):
				var raw = config.get_value("Controls", key, null)
				if key.begins_with("auto_stick_"):
					var dev_str_as: String = key.trim_prefix("auto_stick_")
					if dev_str_as.is_valid_int():
						if raw is bool:
							device_auto_stick[int(dev_str_as)] = AutoStickMode.ON_ALWAYS if raw else AutoStickMode.OFF
						else:
							device_auto_stick[int(dev_str_as)] = clampi(int(raw), AutoStickMode.OFF, AutoStickMode.ON_FOR_OFFENSE)
					continue
				if not (raw is Dictionary):
					continue
				if key.begins_with("kb_"):
					var dev_str: String = key.trim_prefix("kb_")
					if dev_str.is_valid_int():
						var dev_id: int = int(dev_str)
						if is_keyboard_device(dev_id):
							var merged: Dictionary = _default_kb_bindings(dev_id)
							for act in KEYBOARD_ACTIONS:
								if raw.has(act) and int(raw[act]) > 0 and int(raw[act]) != KEY_ESCAPE:
									merged[act] = int(raw[act])
							keyboard_bindings[dev_id] = merged
				elif key.begins_with("joy_"):
					var dev_str: String = key.trim_prefix("joy_")
					if dev_str.is_valid_int():
						var dev_id: int = int(dev_str)
						if dev_id >= 0:
							var merged: Dictionary = _default_joy_bindings()
							for act in GAMEPAD_ACTIONS:
								if raw.has(act) and raw[act] is Dictionary:
									var b: Dictionary = raw[act]
									var btype: String = str(b.get("type", "button"))
									var code: int = int(b.get("code", -1))
									if btype == "button" and code >= 0 and code != JOY_BUTTON_START and code != JOY_BUTTON_GUIDE:
										merged[act] = {"type": "button", "code": code}
									elif btype == "axis" and (code == JOY_AXIS_TRIGGER_LEFT or code == JOY_AXIS_TRIGGER_RIGHT):
										merged[act] = {"type": "axis", "code": code}
							joypad_bindings[dev_id] = merged


func save_settings() -> void:
	var config = ConfigFile.new()
	config.set_value("Settings", "use_onscreen_controls", use_onscreen_controls)
	config.set_value("Settings", "home_team_index", home_team_index)
	config.set_value("Settings", "away_team_index", away_team_index)
	config.set_value("Settings", "sfx_volume", sfx_volume)
	config.set_value("Settings", "ot_mode", ot_mode)
	config.set_value("Settings", "match_mode", match_mode)
	for dev_id in keyboard_bindings.keys():
		config.set_value("Controls", "kb_%d" % int(dev_id), keyboard_bindings[dev_id])
	for dev_id in joypad_bindings.keys():
		config.set_value("Controls", "joy_%d" % int(dev_id), joypad_bindings[dev_id])
	for dev_id in device_auto_stick.keys():
		config.set_value("Controls", "auto_stick_%d" % int(dev_id), clampi(int(device_auto_stick[dev_id]), AutoStickMode.OFF, AutoStickMode.ON_FOR_OFFENSE))
	config.save(save_path)


func _pick_unused_number(used_numbers: Dictionary) -> int:
	var available: Array[int] = []
	for n in range(1, 99):
		if not used_numbers.has(n):
			available.append(n)
	var chosen: int = available[randi() % available.size()] if not available.is_empty() else randi_range(1, 98)
	used_numbers[chosen] = true
	return chosen


func _pick_unused_name(used_names: Dictionary) -> String:
	for _attempt in range(30):
		var candidate: String = FIRST_NAMES[randi() % FIRST_NAMES.size()] + " " + LAST_NAMES[randi() % LAST_NAMES.size()]
		if not used_names.has(candidate):
			used_names[candidate] = true
			return candidate
	var fallback: String = FIRST_NAMES[randi() % FIRST_NAMES.size()] + " " + LAST_NAMES[randi() % LAST_NAMES.size()]
	used_names[fallback] = true
	return fallback


func _generate_player_profile(used_numbers: Dictionary, used_names: Dictionary = {}) -> Dictionary:
	var st: Array[Color] = random_skin_tone()
	var eye: Color = random_eye_color()
	var num: int = _pick_unused_number(used_numbers)
	var pname: String = _pick_unused_name(used_names)
	return {
		"skin": st[0].to_html(false),
		"nose": st[1].to_html(false),
		"eye": eye.to_html(false),
		"number": num,
		"name": pname,
	}


func _is_valid_player_profile(profile: Variant, used_numbers: Dictionary) -> bool:
	if not (profile is Dictionary):
		return false
	for key in ["skin", "nose", "eye"]:
		if not profile.has(key) or not (profile[key] is String) or not Color.html_is_valid(profile[key]):
			return false
	if not profile.has("number"):
		return false
	var raw_num = profile["number"]
	if not (raw_num is int or raw_num is float):
		return false
	var num: int = int(raw_num)
	if num < 1 or num > 98 or used_numbers.has(num):
		return false
	return true


func _generate_team_roster(skater_count: int) -> Dictionary:
	var used_numbers: Dictionary = {}
	var used_names: Dictionary = {}
	var goalie: Dictionary = _generate_player_profile(used_numbers, used_names)
	var skaters: Array = []
	for _i in range(skater_count):
		skaters.append([
			_generate_player_profile(used_numbers, used_names),
			_generate_player_profile(used_numbers, used_names),
		])
	return {
		"goalie": goalie,
		"skaters": skaters,
	}


func _ensure_team_roster(team_name: String, skater_count: int) -> bool:
	if not team_rosters.has(team_name) or not (team_rosters[team_name] is Dictionary):
		team_rosters[team_name] = _generate_team_roster(skater_count)
		return true

	var dirty: bool = false
	var roster: Dictionary = team_rosters[team_name]
	var used_numbers: Dictionary = {}
	var used_names: Dictionary = {}

	# Collect valid existing goalie & skater numbers first so generated replacements don't collide
	var goalie_valid: bool = false
	if roster.has("goalie") and _is_valid_player_profile(roster["goalie"], used_numbers):
		roster["goalie"]["number"] = int(roster["goalie"]["number"])
		used_numbers[roster["goalie"]["number"]] = true
		var gname: String = str(roster["goalie"].get("name", "")).strip_edges()
		if gname == "":
			roster["goalie"]["name"] = _pick_unused_name(used_names)
			dirty = true
		else:
			used_names[gname] = true
		goalie_valid = true

	var existing_skaters: Array = roster["skaters"] if (roster.has("skaters") and roster["skaters"] is Array) else []
	var valid_slots: Array = []
	for i in range(skater_count):
		var slot_arr: Array = existing_skaters[i] if (i < existing_skaters.size() and existing_skaters[i] is Array) else []
		var pair_valid: Array = [false, false]
		for v in range(2):
			if v < slot_arr.size() and _is_valid_player_profile(slot_arr[v], used_numbers):
				slot_arr[v]["number"] = int(slot_arr[v]["number"])
				used_numbers[slot_arr[v]["number"]] = true
				var sname: String = str(slot_arr[v].get("name", "")).strip_edges()
				if sname == "":
					slot_arr[v]["name"] = _pick_unused_name(used_names)
					dirty = true
				else:
					used_names[sname] = true
				pair_valid[v] = true
		valid_slots.append(pair_valid)

	if not goalie_valid:
		roster["goalie"] = _generate_player_profile(used_numbers, used_names)
		dirty = true

	var normalized_skaters: Array = []
	for i in range(skater_count):
		var slot_arr: Array = existing_skaters[i] if (i < existing_skaters.size() and existing_skaters[i] is Array) else []
		if slot_arr.size() != 2:
			dirty = true
		var pair: Array = []
		for v in range(2):
			if valid_slots[i][v]:
				pair.append(slot_arr[v])
			else:
				pair.append(_generate_player_profile(used_numbers, used_names))
				dirty = true
		normalized_skaters.append(pair)
	if not roster.has("skaters") or not (roster["skaters"] is Array) or roster["skaters"].size() != skater_count:
		dirty = true
	roster["skaters"] = normalized_skaters
	team_rosters[team_name] = roster
	return dirty


func derive_nose_color(skin_col: Color) -> Color:
	return Color(
		clampf(skin_col.r * 0.786, 0.0, 1.0),
		clampf(skin_col.g * 0.820, 0.0, 1.0),
		clampf(skin_col.b * 0.688, 0.0, 1.0),
		1.0
	)


func get_roster_player_profile(team_index: int, is_goalie: bool, skater_index: int, variant_index: int) -> Dictionary:
	var roster: Dictionary = get_team_roster(team_index)
	if roster.is_empty():
		return {}
	if is_goalie:
		var g = roster.get("goalie", {})
		return g if g is Dictionary else {}
	var skaters: Array = roster.get("skaters", [])
	if skater_index >= 0 and skater_index < skaters.size():
		var pair: Array = skaters[skater_index]
		if variant_index >= 0 and variant_index < pair.size() and pair[variant_index] is Dictionary:
			return pair[variant_index]
	return {}


func find_roster_member_by_number(team_index: int, number: int) -> Dictionary:
	var roster: Dictionary = get_team_roster(team_index)
	if roster.is_empty():
		return {}
	var g = roster.get("goalie", {})
	if g is Dictionary and int(g.get("number", -1)) == number:
		return {
			"found": true,
			"is_goalie": true,
			"slot": -1,
			"variant": 0,
			"profile": g,
		}
	var skaters: Array = roster.get("skaters", [])
	for i in range(skaters.size()):
		var pair = skaters[i]
		if pair is Array:
			for v in range(pair.size()):
				var p = pair[v]
				if p is Dictionary and int(p.get("number", -1)) == number:
					return {
						"found": true,
						"is_goalie": false,
						"slot": i,
						"variant": v,
						"profile": p,
					}
	return {}


func update_roster_player(team_index: int, is_goalie: bool, skater_index: int, variant_index: int, updates: Dictionary) -> Dictionary:
	var profile: Dictionary = get_roster_player_profile(team_index, is_goalie, skater_index, variant_index)
	if profile.is_empty():
		return {"changed": false}

	var old_num: int = int(profile.get("number", 1))
	var new_num: int = old_num
	var swapped: bool = false

	if updates.has("name"):
		var cleaned: String = str(updates["name"]).strip_edges()
		if cleaned != "":
			profile["name"] = cleaned

	if updates.has("skin"):
		var raw_skin = updates["skin"]
		var skin_col: Color = raw_skin if raw_skin is Color else Color.from_string(str(raw_skin), skin_tone)
		profile["skin"] = skin_col.to_html(false)
		if updates.has("nose"):
			var raw_nose = updates["nose"]
			var nose_col: Color = raw_nose if raw_nose is Color else Color.from_string(str(raw_nose), derive_nose_color(skin_col))
			profile["nose"] = nose_col.to_html(false)
		else:
			profile["nose"] = derive_nose_color(skin_col).to_html(false)

	if updates.has("eye"):
		var raw_eye = updates["eye"]
		var eye_col: Color = raw_eye if raw_eye is Color else Color.from_string(str(raw_eye), eye_color)
		profile["eye"] = eye_col.to_html(false)

	if updates.has("number"):
		new_num = clampi(int(updates["number"]), 1, 98)
		if new_num != old_num:
			var existing: Dictionary = find_roster_member_by_number(team_index, new_num)
			if existing.get("found", false):
				var same_member: bool = (
					bool(existing["is_goalie"]) == is_goalie
					and int(existing["slot"]) == skater_index
					and int(existing["variant"]) == variant_index
				)
				if not same_member:
					var other_profile: Dictionary = existing["profile"]
					other_profile["number"] = old_num
					swapped = true
			profile["number"] = new_num

	save_rosters()
	return {
		"changed": true,
		"old_number": old_num,
		"new_number": new_num,
		"swapped": swapped,
	}


func set_roster_player_name(team_index: int, is_goalie: bool, skater_index: int, variant_index: int, new_name: String) -> void:
	update_roster_player(team_index, is_goalie, skater_index, variant_index, {"name": new_name})


func load_or_generate_rosters() -> void:
	team_rosters = {}
	var dirty: bool = false

	if FileAccess.file_exists(rosters_path):
		var file := FileAccess.open(rosters_path, FileAccess.READ)
		if file != null:
			var json := JSON.new()
			var err := json.parse(file.get_as_text())
			if err == OK and json.data is Dictionary:
				team_rosters = json.data
			else:
				dirty = true
		else:
			dirty = true
	else:
		dirty = true

	for team_data in StatBook.TEAMS:
		var team_name: String = team_data["name"]
		var skater_count: int = team_data["composition"].size()
		if _ensure_team_roster(team_name, skater_count):
			dirty = true

	if dirty:
		save_rosters()


func save_rosters() -> void:
	var file := FileAccess.open(rosters_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(team_rosters, "\t"))


func get_team_roster(team_index: int) -> Dictionary:
	if team_index < 0 or team_index >= StatBook.TEAMS.size():
		return {}
	var team_data: Dictionary = StatBook.TEAMS[team_index]
	var team_name: String = team_data["name"]
	var skater_count: int = team_data["composition"].size()
	if _ensure_team_roster(team_name, skater_count):
		save_rosters()
	return team_rosters[team_name]


func get_goalie_profile(team_index: int) -> Dictionary:
	var roster: Dictionary = get_team_roster(team_index)
	return roster.get("goalie", {})


func get_skater_variants(team_index: int, skater_index: int) -> Array:
	var roster: Dictionary = get_team_roster(team_index)
	var skaters: Array = roster.get("skaters", [])
	if skater_index >= 0 and skater_index < skaters.size():
		return skaters[skater_index]
	return []


func apply_player_profile(material: ShaderMaterial, profile: Dictionary) -> int:
	if material == null or profile.is_empty():
		return 0
	var skin_col: Color = Color.from_string(str(profile.get("skin", "")), skin_tone)
	var nose_col: Color = Color.from_string(str(profile.get("nose", "")), nose_color)
	var eye_col: Color = Color.from_string(str(profile.get("eye", "")), eye_color)
	var num: int = clampi(int(profile.get("number", 1)), 1, 98)
	material.set("shader_parameter/skin", color_to_vec4(skin_tone))
	material.set("shader_parameter/nose", color_to_vec4(nose_color))
	material.set("shader_parameter/eye", color_to_vec4(eye_color))
	material.set("shader_parameter/replace_skin", color_to_vec4(skin_col))
	material.set("shader_parameter/replace_nose", color_to_vec4(nose_col))
	material.set("shader_parameter/replace_eye", color_to_vec4(eye_col))
	var number_tex: ImageTexture = get_number_texture(num)
	if number_tex:
		material.set("shader_parameter/number_tex", number_tex)
	return num

func random_hair_color() -> Color: 	
	var h: float = 0.0 
	var s: float = 0.0
	var v: float = 0.0 	 	
	var hair_type_roll = randf() 	
	if hair_type_roll < 0.40: 
		h = randf_range(0.05, 0.09) 
		s = randf_range(0.40, 0.70) 
		v = randf_range(0.15, 0.40) 
	elif hair_type_roll < 0.75: 
		h = randf_range(0.05, 0.10) 
		s = randf_range(0.10, 0.30) 
		v = randf_range(0.05, 0.15) 
	elif hair_type_roll < 0.92: 
		h = randf_range(0.08, 0.14) 
		s = randf_range(0.30, 0.60) 
		v = randf_range(0.60, 0.90) 
	else: 
		h = randf_range(0.00, 0.06) 
		s = randf_range(0.60, 0.85) 
		v = randf_range(0.30, 0.70)
	return Color.from_hsv(h, s, v)

var hair_bucket = [] #I realize I could have just used a counter and kept 1 copy of the color, to reduce memory, but who cares
func generate_random_hair_color() -> Color:
	if hair_bucket.is_empty():
		var val = random_hair_color()
		for I in randi_range(1, 6):
			hair_bucket.push_back(val)
	return hair_bucket.pop_back()

func random_eye_color() -> Color: 
	var roll = randf() 
	if roll < 0.70: 
		return Color.from_hsv(randf_range(0.05, 0.11), randf_range(0.5, 0.8), randf_range(0.2, 0.5)) 
	elif roll < 0.85: 
		return Color.from_hsv(randf_range(0.52, 0.64), randf_range(0.2, 0.5), randf_range(0.6, 0.9)) 
	elif roll < 0.95: 
		return Color.from_hsv(randf_range(0.09, 0.14), randf_range(0.4, 0.6), randf_range(0.3, 0.6)) 
	else: 
		return Color.from_hsv(randf_range(0.20, 0.36), randf_range(0.3, 0.6), randf_range(0.4, 0.7))

var eye_bucket = []
func generate_random_eye_color() -> Color: 
	if eye_bucket.is_empty():
		var val = random_eye_color()
		for I in randi_range(1, 6):
			eye_bucket.push_back(val)
	return eye_bucket.pop_back()

func random_skin_tone() -> Array[Color]:
	var s = (pow(randf()*.99, 7))
	return [skin_tone.darkened(s), nose_color.darkened(s)]

var skin_bucket = []
func generate_random_skin_tone() -> Array[Color]:
	if skin_bucket.is_empty():
		var val = random_skin_tone()
		for I in randi_range(1, 6):
			skin_bucket.push_back(val)
	return skin_bucket.pop_back()
