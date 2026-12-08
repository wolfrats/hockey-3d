extends Control

var home_idx: int = 0
var away_idx: int = 1

@onready var home_label = %HomeLabel
@onready var home_head = %HomeHead
@onready var home_body = %HomeBody
@onready var home_foot = %HomeFoot

@onready var away_label = %AwayLabel
@onready var away_head = %AwayHead
@onready var away_body = %AwayBody
@onready var away_foot = %AwayFoot

@onready var home_difficulty = %HomeDifficulty
@onready var home_difficulty_label = %HomeDifficultyLabel
@onready var away_difficulty = %AwayDifficulty
@onready var away_difficulty_label = %AwayDifficultyLabel

const TIME_MAP = 	[
	["30s", 30],
	["1 min", 60],
	["2 min", 120],
	["3 min", 180],
	["4 min", 240]	
]

const OT_LABELS = [
	"Overtime: Ties Allowed",
	"Overtime: 3v3 Sudden Death",
	"Overtime: 3v3 OT + Shootout"
]

var ot_btn: Button = null
var mode_btn: Button = null

func _ready() -> void:
	Season.season_on = false
	home_idx = Globals.home_team_index
	away_idx = Globals.away_team_index
	Globals.period_length = TIME_MAP[2][1]
	$VBoxContainer.add_theme_constant_override("separation", 12)
	%GoalieControl.button_pressed = Globals.allow_goalie_control
	home_difficulty.value = Globals.home_ai_difficulty
	away_difficulty.value = Globals.away_ai_difficulty
	home_difficulty.value_changed.connect(_on_home_difficulty_changed)
	away_difficulty.value_changed.connect(_on_away_difficulty_changed)
	_on_home_difficulty_changed(home_difficulty.value)
	_on_away_difficulty_changed(away_difficulty.value)

	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 10)
	$VBoxContainer.add_child(mode_row)
	$VBoxContainer.move_child(mode_row, %GoalieControl.get_index())

	var mode_prev := Button.new()
	mode_prev.custom_minimum_size = Vector2(54, 42)
	mode_prev.text = "<"
	mode_prev.pressed.connect(_on_mode_prev_pressed)
	mode_row.add_child(mode_prev)

	mode_btn = Button.new()
	mode_btn.custom_minimum_size = Vector2(280, 42)
	mode_btn.pressed.connect(_on_mode_next_pressed)
	mode_row.add_child(mode_btn)

	var mode_next := Button.new()
	mode_next.custom_minimum_size = Vector2(54, 42)
	mode_next.text = ">"
	mode_next.pressed.connect(_on_mode_next_pressed)
	mode_row.add_child(mode_next)

	ot_btn = Button.new()
	ot_btn.custom_minimum_size = Vector2(340, 42)
	ot_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ot_btn.text = OT_LABELS[clampi(Globals.ot_mode, 0, OT_LABELS.size() - 1)]
	ot_btn.pressed.connect(_on_ot_mode_pressed)
	$VBoxContainer.add_child(ot_btn)
	$VBoxContainer.move_child(ot_btn, $VBoxContainer/Buttons.get_index())

	_update_mode_ui()
	$VBoxContainer/Buttons/Play.grab_focus()
	update_ui()

func _update_mode_ui() -> void:
	Globals.match_mode = clampi(Globals.match_mode, 0, Globals.MATCH_MODE_LABELS.size() - 1)
	if mode_btn:
		mode_btn.text = "Mode: %s" % Globals.MATCH_MODE_LABELS[Globals.match_mode]
	var is_shootout_only: bool = (Globals.match_mode == Globals.MatchMode.MODE_SHOOTOUT)
	%TimeLabel.visible = not is_shootout_only
	%Time.visible = not is_shootout_only
	if ot_btn:
		ot_btn.visible = not is_shootout_only

func _on_mode_prev_pressed() -> void:
	var count: int = Globals.MATCH_MODE_LABELS.size()
	Globals.match_mode = (Globals.match_mode - 1 + count) % count
	_update_mode_ui()
	Globals.save_settings()

func _on_mode_next_pressed() -> void:
	Globals.match_mode = (Globals.match_mode + 1) % Globals.MATCH_MODE_LABELS.size()
	_update_mode_ui()
	Globals.save_settings()

func _on_ot_mode_pressed() -> void:
	Globals.ot_mode = (Globals.ot_mode + 1) % OT_LABELS.size()
	if ot_btn:
		ot_btn.text = OT_LABELS[Globals.ot_mode]
	Globals.save_settings()

func _on_home_difficulty_changed(value: float) -> void:
	home_difficulty_label.text = "AI: Hard" if value == 1 else "AI: Extra Hard" if value > 1.5 else "AI: Easy"

func _on_away_difficulty_changed(value: float) -> void:
	away_difficulty_label.text = "AI: Hard" if value == 1 else "AI: Extra Hard" if value > 1.5 else "AI: Easy"

func update_ui() -> void:
	var home_team = StatBook.TEAMS[home_idx]
	var away_team = StatBook.TEAMS[away_idx]

	home_label.text = home_team["name"]
	home_head.color = home_team["head_color"]
	home_body.color = home_team["body_color"]
	home_foot.color = home_team["foot_color"]

	away_label.text = away_team["name"]
	away_head.color = away_team.get("away_head_color", away_team["head_color"])
	away_body.color = away_team.get("away_body_color", away_team["body_color"])
	away_foot.color = away_team.get("away_foot_color", away_team["foot_color"])

func _on_home_prev_pressed() -> void:
	home_idx -= 1
	if home_idx < 0:
		home_idx = StatBook.TEAMS.size() - 1
	update_ui()

func _on_home_next_pressed() -> void:
	home_idx += 1
	if home_idx >= StatBook.TEAMS.size():
		home_idx = 0
	update_ui()

func _on_away_prev_pressed() -> void:
	away_idx -= 1
	if away_idx < 0:
		away_idx = StatBook.TEAMS.size() - 1
	update_ui()

func _on_away_next_pressed() -> void:
	away_idx += 1
	if away_idx >= StatBook.TEAMS.size():
		away_idx = 0
	update_ui()

func _on_play_pressed() -> void:
	Globals.allow_goalie_control = %GoalieControl.button_pressed
	Globals.home_team_index = home_idx
	Globals.away_team_index = away_idx
	Globals.home_ai_difficulty = int(home_difficulty.value)
	Globals.away_ai_difficulty = int(away_difficulty.value)
	Globals.save_settings()
	Globals.update_team_textures()
	get_tree().change_scene_to_file("res://objects/environment/match_rink.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://menu/main_menu.tscn")

func _on_time_value_changed(value: float) -> void:
	var setting = TIME_MAP[int(value)]
	%TimeLabel.text = "Period Length: " + setting[0]
	Globals.period_length = setting[1]
