extends Control

const MAX_PLAYERS: int = 4

const HOME_ACTIVE_BG := Color(0.14, 0.37, 0.68, 0.96)
const HOME_ACTIVE_HOVER := Color(0.18, 0.44, 0.78, 0.98)
const HOME_ACTIVE_BORDER := Color(0.50, 0.82, 1.0, 1.0)

const AWAY_ACTIVE_BG := Color(0.68, 0.23, 0.18, 0.96)
const AWAY_ACTIVE_HOVER := Color(0.78, 0.29, 0.22, 0.98)
const AWAY_ACTIVE_BORDER := Color(1.0, 0.62, 0.44, 1.0)

const SIDE_INACTIVE_BG := Color(0.10, 0.13, 0.19, 0.86)
const SIDE_INACTIVE_HOVER := Color(0.18, 0.23, 0.33, 0.94)
const SIDE_INACTIVE_BORDER := Color(0.26, 0.32, 0.44, 0.8)

@onready var subtitle_label: Label = %Subtitle
@onready var board_container: VBoxContainer = %BoardContainer
@onready var footer_hint: Label = %FooterHint
@onready var clear_button: Button = %Clear
@onready var back_button: Button = %Back

var home_count_label: Label = null
var away_count_label: Label = null
var home_team_label: Label = null
var away_team_label: Label = null
var home_swatch: ColorRect = null
var away_swatch: ColorRect = null
var home_badges_box: HBoxContainer = null
var away_badges_box: HBoxContainer = null

var slot_rows: Array[Dictionary] = []
var joy_axis_state: Dictionary = {} # device_id -> {"x": int, "y": int}

# Rebinding modal state
var rebind_overlay: Control = null
var rebind_slot_idx: int = -1
var rebind_device_id: int = -1
var listening_action: String = ""
var rebind_listen_ready_ms: int = 0
var rebind_trigger_armed: Dictionary = {}
var rebind_action_buttons: Dictionary = {} # action -> Button
var rebind_status_label: Label = null


func _ready() -> void:
	_build_board_ui()
	_style_bottom_buttons()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	update_ui()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	update_ui()


func _play_ui_sound(sound_name: String) -> void:
	Globals.play_sound_at(sound_name, get_viewport_rect().size * 0.5, false)


func _make_stylebox(bg: Color, border: Color, border_w: int = 2, radius: int = 8, pad_x: int = 10, pad_y: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _apply_button_styles(btn: Button, normal_bg: Color, hover_bg: Color, border: Color, text_col: Color, border_w: int = 2, radius: int = 7) -> void:
	var n_sb := _make_stylebox(normal_bg, border, border_w, radius, 10, 4)
	var h_sb := _make_stylebox(hover_bg, border.lightened(0.18), border_w, radius, 10, 4)
	var p_sb := _make_stylebox(normal_bg.darkened(0.12), border, border_w, radius, 10, 4)
	var d_sb := _make_stylebox(Color(normal_bg.r, normal_bg.g, normal_bg.b, 0.35), Color(border.r, border.g, border.b, 0.35), 1, radius, 10, 4)
	var f_sb := _make_stylebox(hover_bg, Color(1.0, 0.92, 0.40, 1.0), 3, radius, 10, 4)
	btn.add_theme_stylebox_override("normal", n_sb)
	btn.add_theme_stylebox_override("hover", h_sb)
	btn.add_theme_stylebox_override("pressed", p_sb)
	btn.add_theme_stylebox_override("disabled", d_sb)
	btn.add_theme_stylebox_override("focus", f_sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col.lightened(0.08))
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(text_col.r, text_col.g, text_col.b, 0.42))


func _style_bottom_buttons() -> void:
	_apply_button_styles(
		clear_button,
		Color(0.28, 0.14, 0.16, 0.92),
		Color(0.42, 0.18, 0.21, 0.96),
		Color(0.75, 0.36, 0.38, 0.9),
		Color(0.98, 0.90, 0.90),
		2, 8
	)
	_apply_button_styles(
		back_button,
		Color(0.14, 0.36, 0.24, 0.94),
		Color(0.19, 0.48, 0.31, 0.98),
		Color(0.45, 0.88, 0.58, 0.95),
		Color(0.96, 1.0, 0.96),
		2, 8
	)


func _build_board_ui() -> void:
	# Team Matchup Summary Header Bar
	var header_panel := PanelContainer.new()
	header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(Color(0.07, 0.10, 0.16, 0.93), Color(0.36, 0.48, 0.65, 0.85), 2, 10, 16, 8)
	)
	board_container.add_child(header_panel)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 12)
	header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	header_panel.add_child(header_hbox)

	# Home Side Summary
	var home_box := HBoxContainer.new()
	home_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_box.add_theme_constant_override("separation", 10)
	home_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	header_hbox.add_child(home_box)

	home_swatch = ColorRect.new()
	home_swatch.custom_minimum_size = Vector2(22, 28)
	home_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	home_box.add_child(home_swatch)

	var home_text_col := VBoxContainer.new()
	home_text_col.add_theme_constant_override("separation", 0)
	home_box.add_child(home_text_col)

	home_count_label = Label.new()
	home_count_label.text = "HOME (0)"
	home_count_label.add_theme_font_size_override("font_size", 20)
	home_count_label.add_theme_color_override("font_color", Color(0.56, 0.86, 1.0))
	home_text_col.add_child(home_count_label)

	home_team_label = Label.new()
	home_team_label.text = ""
	home_team_label.add_theme_font_size_override("font_size", 13)
	home_team_label.add_theme_color_override("font_color", Color(0.75, 0.83, 0.93))
	home_text_col.add_child(home_team_label)

	home_badges_box = HBoxContainer.new()
	home_badges_box.add_theme_constant_override("separation", 6)
	home_badges_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	home_box.add_child(home_badges_box)

	# VS Divider
	var vs_lbl := Label.new()
	vs_lbl.text = "VS"
	vs_lbl.custom_minimum_size = Vector2(56, 0)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_lbl.add_theme_font_size_override("font_size", 24)
	vs_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	header_hbox.add_child(vs_lbl)

	# Away Side Summary
	var away_box := HBoxContainer.new()
	away_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	away_box.add_theme_constant_override("separation", 10)
	away_box.alignment = BoxContainer.ALIGNMENT_END
	header_hbox.add_child(away_box)

	away_badges_box = HBoxContainer.new()
	away_badges_box.add_theme_constant_override("separation", 6)
	away_badges_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	away_box.add_child(away_badges_box)

	var away_text_col := VBoxContainer.new()
	away_text_col.add_theme_constant_override("separation", 0)
	away_box.add_child(away_text_col)

	away_count_label = Label.new()
	away_count_label.text = "AWAY (0)"
	away_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	away_count_label.add_theme_font_size_override("font_size", 20)
	away_count_label.add_theme_color_override("font_color", Color(1.0, 0.64, 0.46))
	away_text_col.add_child(away_count_label)

	away_team_label = Label.new()
	away_team_label.text = ""
	away_team_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	away_team_label.add_theme_font_size_override("font_size", 13)
	away_team_label.add_theme_color_override("font_color", Color(0.75, 0.83, 0.93))
	away_text_col.add_child(away_team_label)

	away_swatch = ColorRect.new()
	away_swatch.custom_minimum_size = Vector2(22, 28)
	away_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	away_box.add_child(away_swatch)

	# 4 Player Slot Cards
	slot_rows.clear()
	for i in range(MAX_PLAYERS):
		slot_rows.append(_create_player_slot_row(i))


func _create_player_slot_row(slot_idx: int) -> Dictionary:
	var pcol: Color = Globals.player_colors[slot_idx]

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 74)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_container.add_child(panel)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 12)
	panel.add_child(root_hbox)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(8, 0)
	accent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent.color = pcol
	root_hbox.add_child(accent)

	# --- JOINED STATE ---
	var joined_box := HBoxContainer.new()
	joined_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	joined_box.add_theme_constant_override("separation", 12)
	root_hbox.add_child(joined_box)

	# Player Identity Column
	var id_vbox := VBoxContainer.new()
	id_vbox.custom_minimum_size = Vector2(195, 0)
	id_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_vbox.add_theme_constant_override("separation", 3)
	joined_box.add_child(id_vbox)

	var id_top := HBoxContainer.new()
	id_top.add_theme_constant_override("separation", 8)
	id_vbox.add_child(id_top)

	var badge_panel := PanelContainer.new()
	var badge_text_col: Color = Color(0.08, 0.08, 0.10) if pcol.get_luminance() > 0.55 else Color.WHITE
	badge_panel.add_theme_stylebox_override("panel", _make_stylebox(pcol, pcol.lightened(0.25), 1, 5, 8, 2))
	id_top.add_child(badge_panel)

	var badge_lbl := Label.new()
	badge_lbl.text = "P%d" % (slot_idx + 1)
	badge_lbl.add_theme_font_size_override("font_size", 16)
	badge_lbl.add_theme_color_override("font_color", badge_text_col)
	badge_panel.add_child(badge_lbl)

	var device_lbl := Label.new()
	device_lbl.text = "Keyboard"
	device_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	device_lbl.clip_text = true
	device_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	device_lbl.add_theme_font_size_override("font_size", 18)
	device_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	id_top.add_child(device_lbl)

	var summary_lbl := Label.new()
	summary_lbl.text = ""
	summary_lbl.clip_text = true
	summary_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary_lbl.add_theme_font_size_override("font_size", 12)
	summary_lbl.add_theme_color_override("font_color", Color(0.68, 0.77, 0.89))
	id_vbox.add_child(summary_lbl)

	# Ergonomic HOME / AWAY Side Switcher Track
	var track_panel := PanelContainer.new()
	track_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track_panel.custom_minimum_size = Vector2(210, 52)
	track_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(Color(0.05, 0.07, 0.11, 0.95), Color(0.24, 0.30, 0.42, 0.9), 2, 9, 4, 4)
	)
	joined_box.add_child(track_panel)

	var track_hbox := HBoxContainer.new()
	track_hbox.add_theme_constant_override("separation", 6)
	track_panel.add_child(track_hbox)

	var home_btn := Button.new()
	home_btn.text = "HOME"
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	home_btn.focus_mode = Control.FOCUS_NONE
	home_btn.add_theme_font_size_override("font_size", 19)
	home_btn.pressed.connect(func(): _set_player_team(slot_idx, 0))
	track_hbox.add_child(home_btn)

	var away_btn := Button.new()
	away_btn.text = "AWAY"
	away_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	away_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	away_btn.focus_mode = Control.FOCUS_NONE
	away_btn.add_theme_font_size_override("font_size", 19)
	away_btn.pressed.connect(func(): _set_player_team(slot_idx, 1))
	track_hbox.add_child(away_btn)

	# Per-Player Utility Buttons
	var actions_hbox := HBoxContainer.new()
	actions_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions_hbox.add_theme_constant_override("separation", 8)
	joined_box.add_child(actions_hbox)

	var autostick_btn := Button.new()
	autostick_btn.text = "Auto-Stick: OFF"
	autostick_btn.custom_minimum_size = Vector2(174, 44)
	autostick_btn.focus_mode = Control.FOCUS_NONE
	autostick_btn.add_theme_font_size_override("font_size", 15)
	autostick_btn.tooltip_text = "Cycle Auto-Stick mode: OFF (manual), ALWAYS (full auto), or OFFENSE (manual until puck control)"
	autostick_btn.pressed.connect(func(): _toggle_player_auto_stick(slot_idx))
	actions_hbox.add_child(autostick_btn)

	var autoswap_btn := Button.new()
	autoswap_btn.text = "Auto-Swap: ON"
	autoswap_btn.custom_minimum_size = Vector2(140, 44)
	autoswap_btn.focus_mode = Control.FOCUS_NONE
	autoswap_btn.add_theme_font_size_override("font_size", 15)
	autoswap_btn.tooltip_text = "Automatically switch to the skater nearest the puck or fight"
	autoswap_btn.pressed.connect(func(): _toggle_player_auto_swap(slot_idx))
	actions_hbox.add_child(autoswap_btn)

	var controls_btn := Button.new()
	controls_btn.text = "Controls"
	controls_btn.custom_minimum_size = Vector2(110, 44)
	controls_btn.focus_mode = Control.FOCUS_NONE
	controls_btn.add_theme_font_size_override("font_size", 16)
	controls_btn.tooltip_text = "Rebind this player's keys or controller buttons"
	controls_btn.pressed.connect(func(): _open_rebind_modal(slot_idx))
	actions_hbox.add_child(controls_btn)

	var leave_btn := Button.new()
	leave_btn.text = "X"
	leave_btn.custom_minimum_size = Vector2(44, 44)
	leave_btn.focus_mode = Control.FOCUS_NONE
	leave_btn.add_theme_font_size_override("font_size", 17)
	leave_btn.tooltip_text = "Remove this player"
	_apply_button_styles(
		leave_btn,
		Color(0.28, 0.13, 0.15, 0.9),
		Color(0.46, 0.18, 0.21, 0.96),
		Color(0.74, 0.34, 0.36, 0.85),
		Color(1.0, 0.84, 0.84),
		2, 7
	)
	leave_btn.pressed.connect(func(): _remove_player(slot_idx))
	actions_hbox.add_child(leave_btn)

	# --- OPEN / EMPTY STATE ---
	var empty_box := HBoxContainer.new()
	empty_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty_box.add_theme_constant_override("separation", 12)
	root_hbox.add_child(empty_box)

	var empty_badge_panel := PanelContainer.new()
	empty_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	empty_badge_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(Color(pcol.r, pcol.g, pcol.b, 0.24), Color(pcol.r, pcol.g, pcol.b, 0.5), 1, 5, 8, 2)
	)
	empty_box.add_child(empty_badge_panel)

	var empty_badge_lbl := Label.new()
	empty_badge_lbl.text = "P%d" % (slot_idx + 1)
	empty_badge_lbl.add_theme_font_size_override("font_size", 16)
	empty_badge_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))
	empty_badge_panel.add_child(empty_badge_lbl)

	var prompt_lbl := Label.new()
	prompt_lbl.text = "Open Slot — Press A on a Gamepad to Join"
	prompt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prompt_lbl.add_theme_font_size_override("font_size", 17)
	prompt_lbl.add_theme_color_override("font_color", Color(0.68, 0.75, 0.84))
	empty_box.add_child(prompt_lbl)

	var join_kb1_btn := Button.new()
	join_kb1_btn.text = "+ Join Keyboard"
	join_kb1_btn.custom_minimum_size = Vector2(185, 42)
	join_kb1_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_kb1_btn.focus_mode = Control.FOCUS_NONE
	join_kb1_btn.add_theme_font_size_override("font_size", 16)
	_apply_button_styles(
		join_kb1_btn,
		Color(0.15, 0.29, 0.48, 0.92),
		Color(0.21, 0.39, 0.64, 0.98),
		Color(0.48, 0.74, 0.98, 0.9),
		Color(0.95, 0.98, 1.0),
		2, 7
	)
	join_kb1_btn.pressed.connect(func(): _join_device(Globals.DEVICE_KEYBOARD_1))
	empty_box.add_child(join_kb1_btn)

	var join_kb2_btn := Button.new()
	join_kb2_btn.text = "+ Add Keyboard 2"
	join_kb2_btn.custom_minimum_size = Vector2(185, 42)
	join_kb2_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_kb2_btn.focus_mode = Control.FOCUS_NONE
	join_kb2_btn.add_theme_font_size_override("font_size", 16)
	_apply_button_styles(
		join_kb2_btn,
		Color(0.16, 0.24, 0.34, 0.90),
		Color(0.23, 0.34, 0.48, 0.96),
		Color(0.45, 0.60, 0.78, 0.85),
		Color(0.90, 0.94, 1.0),
		2, 7
	)
	join_kb2_btn.pressed.connect(func(): _join_device(Globals.DEVICE_KEYBOARD_2))
	empty_box.add_child(join_kb2_btn)

	return {
		"panel": panel,
		"accent": accent,
		"joined_box": joined_box,
		"empty_box": empty_box,
		"device_lbl": device_lbl,
		"summary_lbl": summary_lbl,
		"home_btn": home_btn,
		"away_btn": away_btn,
		"autostick_btn": autostick_btn,
		"autoswap_btn": autoswap_btn,
		"controls_btn": controls_btn,
		"leave_btn": leave_btn,
		"prompt_lbl": prompt_lbl,
		"join_kb1_btn": join_kb1_btn,
		"join_kb2_btn": join_kb2_btn,
	}


func _join_device(device_id: int) -> void:
	if Globals.player_devices.size() >= MAX_PLAYERS:
		return
	if Globals.player_devices.has(device_id):
		return
	Globals.player_devices.append(device_id)
	Globals.player_teams.append(0) # Default to Home (0)
	Globals.player_auto_swap.append(true)
	Globals.player_auto_stick.append(Globals.get_device_auto_stick(device_id))
	_play_ui_sound("Blip2")
	update_ui()


func _remove_player(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= Globals.player_devices.size():
		return
	var dev: int = Globals.player_devices[slot_idx]
	joy_axis_state.erase(dev)
	Globals.player_devices.remove_at(slot_idx)
	if slot_idx < Globals.player_teams.size():
		Globals.player_teams.remove_at(slot_idx)
	if slot_idx < Globals.player_auto_swap.size():
		Globals.player_auto_swap.remove_at(slot_idx)
	if slot_idx < Globals.player_auto_stick.size():
		Globals.player_auto_stick.remove_at(slot_idx)
	_play_ui_sound("Blip1")
	update_ui()


func _set_player_team(slot_idx: int, team: int) -> void:
	if slot_idx < 0 or slot_idx >= Globals.player_devices.size():
		return
	while Globals.player_teams.size() <= slot_idx:
		Globals.player_teams.append(0)
	if Globals.player_teams[slot_idx] == team:
		return
	Globals.player_teams[slot_idx] = team
	_play_ui_sound("Blip1")
	update_ui()


func _toggle_player_auto_swap(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= Globals.player_devices.size():
		return
	while Globals.player_auto_swap.size() <= slot_idx:
		Globals.player_auto_swap.append(true)
	Globals.player_auto_swap[slot_idx] = not Globals.player_auto_swap[slot_idx]
	_play_ui_sound("Blip2")
	update_ui()


func _toggle_player_auto_stick(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= Globals.player_devices.size():
		return
	while Globals.player_auto_stick.size() <= slot_idx:
		var d_idx: int = Globals.player_auto_stick.size()
		var d_id: int = Globals.player_devices[d_idx] if d_idx < Globals.player_devices.size() else -1
		Globals.player_auto_stick.append(Globals.get_device_auto_stick(d_id))
	var next_mode: int = (int(Globals.player_auto_stick[slot_idx]) + 1) % 3
	Globals.player_auto_stick[slot_idx] = next_mode
	Globals.set_device_auto_stick(Globals.player_devices[slot_idx], next_mode)
	_play_ui_sound("Blip2")
	update_ui()


func _input(event: InputEvent) -> void:
	# Handle Controls Rebind Modal first so nothing leaks to the board or Globals
	if rebind_overlay != null and is_instance_valid(rebind_overlay):
		_handle_rebind_modal_input(event)
		return

	# Main Setup Screen direct ergonomic input (no UI focus conflicts)
	if event is InputEventKey and event.pressed and not event.is_echo():
		var ev_code: int = int(event.physical_keycode) if event.physical_keycode != 0 else int(event.keycode)
		if ev_code == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_back_pressed()
			return

		var kb1_idx: int = Globals.player_devices.find(Globals.DEVICE_KEYBOARD_1)
		var kb2_idx: int = Globals.player_devices.find(Globals.DEVICE_KEYBOARD_2)
		var kb1: Dictionary = Globals.get_keyboard_bindings(Globals.DEVICE_KEYBOARD_1)
		var kb2: Dictionary = Globals.get_keyboard_bindings(Globals.DEVICE_KEYBOARD_2)

		if kb1_idx == -1:
			if ev_code == KEY_ENTER or ev_code == KEY_KP_ENTER or ev_code == KEY_SPACE \
					or ev_code == KEY_E or ev_code == int(kb1.get("check", KEY_E)):
				_join_device(Globals.DEVICE_KEYBOARD_1)
				get_viewport().set_input_as_handled()
				return
		else:
			if ev_code == int(kb1.get("skate_left", KEY_A)) or (kb2_idx == -1 and ev_code == KEY_LEFT):
				_set_player_team(kb1_idx, 0)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb1.get("skate_right", KEY_D)) or (kb2_idx == -1 and ev_code == KEY_RIGHT):
				_set_player_team(kb1_idx, 1)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb1.get("skate_up", KEY_W)) or ev_code == int(kb1.get("skate_down", KEY_S)) \
					or (kb2_idx == -1 and (ev_code == KEY_UP or ev_code == KEY_DOWN)):
				_toggle_player_auto_swap(kb1_idx)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb1.get("shoot", KEY_SPACE)):
				_toggle_player_auto_stick(kb1_idx)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == KEY_TAB or (ev_code == KEY_R and ev_code != int(kb1.get("skate_up", 0)) and ev_code != int(kb1.get("skate_down", 0)) and ev_code != int(kb1.get("skate_left", 0)) and ev_code != int(kb1.get("skate_right", 0))):
				_open_rebind_modal(kb1_idx)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == KEY_BACKSPACE or ev_code == KEY_DELETE:
				_remove_player(kb1_idx)
				get_viewport().set_input_as_handled()
				return

		if kb2_idx != -1:
			if ev_code == int(kb2.get("skate_left", KEY_LEFT)):
				_set_player_team(kb2_idx, 0)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb2.get("skate_right", KEY_RIGHT)):
				_set_player_team(kb2_idx, 1)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb2.get("skate_up", KEY_UP)) or ev_code == int(kb2.get("skate_down", KEY_DOWN)):
				_toggle_player_auto_swap(kb2_idx)
				get_viewport().set_input_as_handled()
				return
			elif ev_code == int(kb2.get("shoot", KEY_SLASH)):
				_toggle_player_auto_stick(kb2_idx)
				get_viewport().set_input_as_handled()
				return

	elif event is InputEventJoypadButton and event.pressed and not event.is_echo():
		var dev: int = event.device
		var slot_idx: int = Globals.player_devices.find(dev)
		if slot_idx == -1:
			if event.button_index == JOY_BUTTON_B:
				get_viewport().set_input_as_handled()
				_on_back_pressed()
				return
			if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START]:
				_join_device(dev)
				get_viewport().set_input_as_handled()
				return
		else:
			match event.button_index:
				JOY_BUTTON_DPAD_LEFT:
					_set_player_team(slot_idx, 0)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_DPAD_RIGHT:
					_set_player_team(slot_idx, 1)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_Y:
					_toggle_player_auto_swap(slot_idx)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER:
					_toggle_player_auto_stick(slot_idx)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_X:
					_open_rebind_modal(slot_idx)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_B:
					_remove_player(slot_idx)
					get_viewport().set_input_as_handled()
				JOY_BUTTON_START:
					get_viewport().set_input_as_handled()
					_on_back_pressed()
				_:
					pass

	elif event is InputEventJoypadMotion:
		var dev: int = event.device
		var slot_idx: int = Globals.player_devices.find(dev)
		if slot_idx == -1:
			return
		if not joy_axis_state.has(dev):
			joy_axis_state[dev] = {"x": 0, "y": 0}
		var st: Dictionary = joy_axis_state[dev]
		if event.axis == JOY_AXIS_LEFT_X:
			if event.axis_value < -0.55 and int(st["x"]) != -1:
				st["x"] = -1
				_set_player_team(slot_idx, 0)
				get_viewport().set_input_as_handled()
			elif event.axis_value > 0.55 and int(st["x"]) != 1:
				st["x"] = 1
				_set_player_team(slot_idx, 1)
				get_viewport().set_input_as_handled()
			elif absf(event.axis_value) < 0.30:
				st["x"] = 0
		elif event.axis == JOY_AXIS_LEFT_Y:
			if event.axis_value < -0.55 and int(st["y"]) != -1:
				st["y"] = -1
				_toggle_player_auto_swap(slot_idx)
				get_viewport().set_input_as_handled()
			elif event.axis_value > 0.55 and int(st["y"]) != 1:
				st["y"] = 1
				_toggle_player_auto_swap(slot_idx)
				get_viewport().set_input_as_handled()
			elif absf(event.axis_value) < 0.30:
				st["y"] = 0


func _make_mini_player_badge(slot_idx: int) -> PanelContainer:
	var pcol: Color = Globals.player_colors[slot_idx]
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _make_stylebox(pcol, pcol.lightened(0.25), 1, 5, 7, 2))
	var lbl := Label.new()
	lbl.text = "P%d" % (slot_idx + 1)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10) if pcol.get_luminance() > 0.55 else Color.WHITE)
	pill.add_child(lbl)
	return pill


func update_ui() -> void:
	# Sync array lengths defensively
	while Globals.player_teams.size() < Globals.player_devices.size():
		Globals.player_teams.append(0)
	while Globals.player_auto_swap.size() < Globals.player_devices.size():
		Globals.player_auto_swap.append(true)
	while Globals.player_auto_stick.size() < Globals.player_devices.size():
		var dev_as: int = Globals.player_devices[Globals.player_auto_stick.size()]
		Globals.player_auto_stick.append(Globals.get_device_auto_stick(dev_as))

	# Update Team Matchup Header
	var home_team: Dictionary = StatBook.TEAMS[clampi(Globals.home_team_index, 0, StatBook.TEAMS.size() - 1)]
	var away_team: Dictionary = StatBook.TEAMS[clampi(Globals.away_team_index, 0, StatBook.TEAMS.size() - 1)]
	home_swatch.color = home_team["body_color"]
	away_swatch.color = away_team.get("away_body_color", away_team["body_color"])
	home_team_label.text = str(home_team["name"])
	away_team_label.text = str(away_team["name"])

	for child in home_badges_box.get_children():
		child.queue_free()
	for child in away_badges_box.get_children():
		child.queue_free()

	var home_count: int = 0
	var away_count: int = 0
	for i in range(Globals.player_devices.size()):
		if Globals.player_teams[i] == 0:
			home_count += 1
			home_badges_box.add_child(_make_mini_player_badge(i))
		else:
			away_count += 1
			away_badges_box.add_child(_make_mini_player_badge(i))
	home_count_label.text = "HOME (%d)" % home_count
	away_count_label.text = "AWAY (%d)" % away_count

	# Update Subtitle with connected gamepad info
	var connected_pads := Input.get_connected_joypads()
	var unjoined_pads: int = 0
	for pad_id in connected_pads:
		if not Globals.player_devices.has(pad_id):
			unjoined_pads += 1
	var pad_status: String = ""
	if connected_pads.is_empty():
		pad_status = "No gamepads detected"
	elif unjoined_pads > 0:
		pad_status = "%d gamepad%s ready — press A to join" % [unjoined_pads, "s" if unjoined_pads != 1 else ""]
	else:
		pad_status = "All %d connected gamepad%s joined" % [connected_pads.size(), "s" if connected_pads.size() != 1 else ""]

	if Globals.player_devices.is_empty():
		subtitle_label.text = "Press Enter / Space / E or click Join Keyboard  •  %s  (Empty = auto-join Home)" % pad_status
	else:
		subtitle_label.text = "Flick Left / Right or click HOME / AWAY to pick sides  •  %s" % pad_status

	# Update 4 Player Slot Cards
	var kb1_joined: bool = Globals.player_devices.has(Globals.DEVICE_KEYBOARD_1)
	var kb2_joined: bool = Globals.player_devices.has(Globals.DEVICE_KEYBOARD_2)
	var first_open_slot: int = Globals.player_devices.size()

	for i in range(MAX_PLAYERS):
		var row: Dictionary = slot_rows[i]
		var pcol: Color = Globals.player_colors[i]
		var panel: PanelContainer = row["panel"]
		var accent: ColorRect = row["accent"]
		var joined_box: HBoxContainer = row["joined_box"]
		var empty_box: HBoxContainer = row["empty_box"]

		if i < Globals.player_devices.size():
			var dev: int = Globals.player_devices[i]
			var is_home: bool = (Globals.player_teams[i] == 0)
			var auto_on: bool = Globals.player_auto_swap[i]
			var auto_stick_mode: int = Globals.player_auto_stick[i]
			var is_custom: bool = Globals.has_custom_bindings(dev)
			var is_disconnected: bool = (dev >= 0 and not connected_pads.has(dev))

			joined_box.visible = true
			empty_box.visible = false

			var card_border: Color = HOME_ACTIVE_BORDER.darkened(0.25) if is_home else AWAY_ACTIVE_BORDER.darkened(0.25)
			panel.add_theme_stylebox_override(
				"panel",
				_make_stylebox(Color(0.08, 0.11, 0.17, 0.93), card_border, 2, 9, 10, 7)
			)
			accent.color = pcol

			var dev_name: String = Globals.get_device_display_name(dev)
			if is_disconnected:
				dev_name += " [Off]"
			(row["device_lbl"] as Label).text = dev_name
			(row["summary_lbl"] as Label).text = Globals.get_controls_summary_short(dev, auto_stick_mode)

			var home_btn: Button = row["home_btn"]
			var away_btn: Button = row["away_btn"]
			if is_home:
				home_btn.text = "HOME  ✓"
				away_btn.text = "AWAY  >"
				_apply_button_styles(home_btn, HOME_ACTIVE_BG, HOME_ACTIVE_HOVER, HOME_ACTIVE_BORDER, Color.WHITE, 2, 7)
				_apply_button_styles(away_btn, SIDE_INACTIVE_BG, SIDE_INACTIVE_HOVER, SIDE_INACTIVE_BORDER, Color(0.65, 0.72, 0.82), 1, 7)
			else:
				home_btn.text = "<  HOME"
				away_btn.text = "✓  AWAY"
				_apply_button_styles(home_btn, SIDE_INACTIVE_BG, SIDE_INACTIVE_HOVER, SIDE_INACTIVE_BORDER, Color(0.65, 0.72, 0.82), 1, 7)
				_apply_button_styles(away_btn, AWAY_ACTIVE_BG, AWAY_ACTIVE_HOVER, AWAY_ACTIVE_BORDER, Color.WHITE, 2, 7)

			var stick_btn: Button = row["autostick_btn"]
			if auto_stick_mode == Globals.AutoStickMode.ON_ALWAYS:
				stick_btn.text = "Auto-Stick: ALWAYS"
				stick_btn.tooltip_text = "Auto-Stick: ALWAYS — automatic stick control & puck pickup; hold Shoot to aim & fire, press Pass to pass"
				_apply_button_styles(
					stick_btn,
					Color(0.11, 0.27, 0.42, 0.94),
					Color(0.15, 0.36, 0.56, 0.98),
					Color(0.38, 0.78, 1.0, 0.95),
					Color(0.90, 0.98, 1.0),
					2, 7
				)
			elif auto_stick_mode == Globals.AutoStickMode.ON_FOR_OFFENSE:
				stick_btn.text = "Auto-Stick: OFFENSE"
				stick_btn.tooltip_text = "Auto-Stick: OFFENSE — manual 3D stick until you gain control of the puck, then automatic stickhandling, shooting & passing"
				_apply_button_styles(
					stick_btn,
					Color(0.24, 0.17, 0.42, 0.94),
					Color(0.33, 0.23, 0.56, 0.98),
					Color(0.68, 0.54, 1.0, 0.95),
					Color(0.95, 0.92, 1.0),
					2, 7
				)
			else:
				stick_btn.text = "Auto-Stick: OFF"
				stick_btn.tooltip_text = "Auto-Stick: OFF — full manual 3D stick control at all times"
				_apply_button_styles(
					stick_btn,
					Color(0.14, 0.16, 0.22, 0.88),
					Color(0.22, 0.25, 0.33, 0.94),
					Color(0.38, 0.43, 0.54, 0.85),
					Color(0.76, 0.80, 0.88),
					1, 7
				)

			var auto_btn: Button = row["autoswap_btn"]
			if auto_on:
				auto_btn.text = "Auto-Swap: ON"
				_apply_button_styles(
					auto_btn,
					Color(0.12, 0.30, 0.22, 0.92),
					Color(0.16, 0.40, 0.29, 0.96),
					Color(0.38, 0.78, 0.54, 0.9),
					Color(0.88, 1.0, 0.92),
					2, 7
				)
			else:
				auto_btn.text = "Auto-Swap: OFF"
				_apply_button_styles(
					auto_btn,
					Color(0.14, 0.16, 0.22, 0.88),
					Color(0.22, 0.25, 0.33, 0.94),
					Color(0.38, 0.43, 0.54, 0.85),
					Color(0.76, 0.80, 0.88),
					1, 7
				)

			var ctrl_btn: Button = row["controls_btn"]
			if is_custom:
				ctrl_btn.text = "Controls *"
				_apply_button_styles(
					ctrl_btn,
					Color(0.30, 0.24, 0.10, 0.94),
					Color(0.42, 0.34, 0.14, 0.98),
					Color(0.95, 0.78, 0.28, 0.95),
					Color(1.0, 0.95, 0.76),
					2, 7
				)
			else:
				ctrl_btn.text = "Controls"
				_apply_button_styles(
					ctrl_btn,
					Color(0.14, 0.20, 0.31, 0.92),
					Color(0.20, 0.29, 0.44, 0.96),
					Color(0.46, 0.60, 0.82, 0.9),
					Color(0.92, 0.96, 1.0),
					2, 7
				)
		else:
			joined_box.visible = false
			empty_box.visible = true

			panel.add_theme_stylebox_override(
				"panel",
				_make_stylebox(Color(0.06, 0.08, 0.12, 0.68), Color(0.22, 0.27, 0.36, 0.6), 1, 9, 10, 7)
			)
			accent.color = Color(pcol.r, pcol.g, pcol.b, 0.28)

			var show_kb1: bool = (i == first_open_slot and not kb1_joined)
			var show_kb2: bool = (i == first_open_slot and kb1_joined and not kb2_joined)
			(row["join_kb1_btn"] as Button).visible = show_kb1
			(row["join_kb2_btn"] as Button).visible = show_kb2

			var prompt_lbl: Label = row["prompt_lbl"]
			if show_kb1:
				prompt_lbl.text = "Open Slot — Press E / Space / Enter (Keyboard) or A (Gamepad) to Join"
			elif show_kb2:
				prompt_lbl.text = "Open Slot — Press A on a Gamepad to Join, or add a 2nd Keyboard player"
			else:
				prompt_lbl.text = "Open Slot — Press A on a Gamepad to Join"

	clear_button.disabled = Globals.player_devices.is_empty()
	if kb1_joined:
		footer_hint.text = "Keyboard: A/D Home/Away • Space Auto-Stick • W/S Auto-Swap • Tab/R Controls • Backspace Leave  |  Gamepad: Stick/D-Pad • A Auto-Stick • Y Swap • X Controls • B Leave"
	else:
		footer_hint.text = "Gamepad: Left/Right = Home/Away  •  A = Auto-Stick  •  Y / Up-Down = Auto-Swap  •  X = Controls  •  B = Leave  •  Start = Done  |  Esc = Done"


# ==============================================================================
# PER-PLAYER CONTROLS REBINDING MODAL
# ==============================================================================

func _open_rebind_modal(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= Globals.player_devices.size():
		return
	_close_rebind_modal()

	rebind_slot_idx = slot_idx
	rebind_device_id = Globals.player_devices[slot_idx]
	listening_action = ""
	rebind_action_buttons.clear()
	rebind_trigger_armed.clear()

	var is_kb: bool = Globals.is_keyboard_device(rebind_device_id)
	var pcol: Color = Globals.player_colors[slot_idx]

	rebind_overlay = Control.new()
	rebind_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rebind_overlay.z_index = 50
	rebind_overlay.theme = theme
	add_child(rebind_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.76)
	rebind_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rebind_overlay.add_child(center)

	var modal_panel := PanelContainer.new()
	modal_panel.custom_minimum_size = Vector2(880 if is_kb else 640, 0)
	modal_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(Color(0.08, 0.11, 0.17, 0.98), pcol.lightened(0.15), 3, 12, 24, 18)
	)
	center.add_child(modal_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	modal_panel.add_child(vbox)

	# Modal Header
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 10)
	vbox.add_child(title_row)

	title_row.add_child(_make_mini_player_badge(slot_idx))

	var title_lbl := Label.new()
	title_lbl.text = "CONTROLS — %s" % Globals.get_device_display_name(rebind_device_id).to_upper()
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35))
	title_row.add_child(title_lbl)

	var inst_lbl := Label.new()
	if is_kb:
		inst_lbl.text = "Select any action, then press the new key to bind. Duplicate keys swap automatically. (Esc cancels)"
	else:
		inst_lbl.text = "Select any action, then press any button or trigger (LT/RT) on this controller. (Esc or Start cancels)"
	inst_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inst_lbl.add_theme_font_size_override("font_size", 14)
	inst_lbl.add_theme_color_override("font_color", Color(0.78, 0.85, 0.95))
	vbox.add_child(inst_lbl)

	# Action Rows
	var first_btn: Button = null
	if is_kb:
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 22)
		vbox.add_child(cols)

		var move_col := VBoxContainer.new()
		move_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		move_col.add_theme_constant_override("separation", 8)
		cols.add_child(move_col)

		var move_hdr := Label.new()
		move_hdr.text = "MOVEMENT"
		move_hdr.add_theme_font_size_override("font_size", 15)
		move_hdr.add_theme_color_override("font_color", Color(0.56, 0.84, 1.0))
		move_col.add_child(move_hdr)

		for act in ["skate_up", "skate_down", "skate_left", "skate_right"]:
			var btn := _add_rebind_action_row(move_col, act)
			if first_btn == null:
				first_btn = btn

		var tip_panel := PanelContainer.new()
		tip_panel.add_theme_stylebox_override(
			"panel",
			_make_stylebox(Color(0.05, 0.08, 0.13, 0.9), Color(0.25, 0.34, 0.48, 0.7), 1, 8, 10, 8)
		)
		move_col.add_child(tip_panel)
		var tip_lbl := Label.new()
		tip_lbl.text = "Fighting uses your bound actions:\nCheck = Jab  •  Shoot = Cross\nPass = Uppercut  •  Grab / Sprint = Block"
		tip_lbl.add_theme_font_size_override("font_size", 13)
		tip_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92))
		tip_panel.add_child(tip_lbl)

		var act_col := VBoxContainer.new()
		act_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_col.add_theme_constant_override("separation", 8)
		cols.add_child(act_col)

		var act_hdr := Label.new()
		act_hdr.text = "ACTIONS"
		act_hdr.add_theme_font_size_override("font_size", 15)
		act_hdr.add_theme_color_override("font_color", Color(1.0, 0.74, 0.45))
		act_col.add_child(act_hdr)

		for act in Globals.GAMEPAD_ACTIONS:
			_add_rebind_action_row(act_col, act)
	else:
		var move_note := PanelContainer.new()
		move_note.add_theme_stylebox_override(
			"panel",
			_make_stylebox(Color(0.06, 0.09, 0.14, 0.9), Color(0.28, 0.38, 0.54, 0.75), 1, 8, 12, 6)
		)
		vbox.add_child(move_note)
		var move_note_lbl := Label.new()
		move_note_lbl.text = "Skating / Aiming: Left Stick (and any unbound D-Pad directions)"
		move_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		move_note_lbl.add_theme_font_size_override("font_size", 14)
		move_note_lbl.add_theme_color_override("font_color", Color(0.74, 0.86, 0.98))
		move_note.add_child(move_note_lbl)

		var list_col := VBoxContainer.new()
		list_col.add_theme_constant_override("separation", 8)
		vbox.add_child(list_col)

		for act in Globals.GAMEPAD_ACTIONS:
			var btn := _add_rebind_action_row(list_col, act)
			if first_btn == null:
				first_btn = btn

	# Status feedback line
	rebind_status_label = Label.new()
	rebind_status_label.text = "Changes save automatically."
	rebind_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rebind_status_label.add_theme_font_size_override("font_size", 15)
	rebind_status_label.add_theme_color_override("font_color", Color(0.70, 0.78, 0.88))
	vbox.add_child(rebind_status_label)

	# Modal Footer Buttons
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Defaults"
	reset_btn.custom_minimum_size = Vector2(190, 42)
	reset_btn.add_theme_font_size_override("font_size", 18)
	_apply_button_styles(
		reset_btn,
		Color(0.28, 0.16, 0.16, 0.92),
		Color(0.42, 0.21, 0.21, 0.96),
		Color(0.76, 0.40, 0.40, 0.9),
		Color(1.0, 0.90, 0.90),
		2, 8
	)
	reset_btn.pressed.connect(_on_rebind_reset_pressed)
	btn_row.add_child(reset_btn)

	var done_btn := Button.new()
	done_btn.text = "Done"
	done_btn.custom_minimum_size = Vector2(160, 42)
	done_btn.add_theme_font_size_override("font_size", 18)
	_apply_button_styles(
		done_btn,
		Color(0.14, 0.36, 0.24, 0.94),
		Color(0.19, 0.48, 0.31, 0.98),
		Color(0.45, 0.88, 0.58, 0.95),
		Color(0.96, 1.0, 0.96),
		2, 8
	)
	done_btn.pressed.connect(_close_rebind_modal)
	btn_row.add_child(done_btn)

	_refresh_rebind_buttons()
	_play_ui_sound("Blip2")
	if first_btn != null:
		first_btn.call_deferred("grab_focus")


func _add_rebind_action_row(parent: VBoxContainer, action: String) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = str(Globals.ACTION_LABELS.get(action, action))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	row.add_child(lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(150, 38)
	btn.add_theme_font_size_override("font_size", 16)
	btn.pressed.connect(func(): _start_listening_for_action(action))
	row.add_child(btn)

	rebind_action_buttons[action] = btn
	return btn


func _refresh_rebind_buttons() -> void:
	for act in rebind_action_buttons.keys():
		var btn: Button = rebind_action_buttons[act]
		if not is_instance_valid(btn):
			continue
		if act == listening_action:
			btn.text = "Press key..." if Globals.is_keyboard_device(rebind_device_id) else "Press button..."
			_apply_button_styles(
				btn,
				Color(0.55, 0.38, 0.06, 0.98),
				Color(0.66, 0.46, 0.09, 1.0),
				Color(1.0, 0.85, 0.25, 1.0),
				Color(1.0, 0.98, 0.85),
				2, 7
			)
		else:
			btn.text = Globals.format_device_binding(rebind_device_id, act)
			_apply_button_styles(
				btn,
				Color(0.13, 0.18, 0.28, 0.94),
				Color(0.20, 0.28, 0.43, 0.98),
				Color(0.45, 0.58, 0.80, 0.9),
				Color(0.95, 0.98, 1.0),
				2, 7
			)


func _set_rebind_status(msg: String, color: Color = Color(0.75, 0.84, 0.95)) -> void:
	if rebind_status_label != null and is_instance_valid(rebind_status_label):
		rebind_status_label.text = msg
		rebind_status_label.add_theme_color_override("font_color", color)


func _start_listening_for_action(action: String) -> void:
	listening_action = action
	rebind_listen_ready_ms = Time.get_ticks_msec() + 100
	rebind_trigger_armed.clear()
	if rebind_device_id >= 0:
		rebind_trigger_armed[JOY_AXIS_TRIGGER_LEFT] = (Input.get_joy_axis(rebind_device_id, JOY_AXIS_TRIGGER_LEFT) < 0.25)
		rebind_trigger_armed[JOY_AXIS_TRIGGER_RIGHT] = (Input.get_joy_axis(rebind_device_id, JOY_AXIS_TRIGGER_RIGHT) < 0.25)
	_refresh_rebind_buttons()
	var act_name: String = str(Globals.ACTION_SHORT_LABELS.get(action, action))
	if Globals.is_keyboard_device(rebind_device_id):
		_set_rebind_status("Listening for %s — press any key (Esc to cancel)..." % act_name, Color(1.0, 0.86, 0.30))
	else:
		_set_rebind_status("Listening for %s — press any button or LT/RT on %s (Esc/Start to cancel)..." % [act_name, Globals.get_device_display_name(rebind_device_id)], Color(1.0, 0.86, 0.30))
	_play_ui_sound("Blip1")


func _cancel_listening() -> void:
	var prev_act: String = listening_action
	listening_action = ""
	_refresh_rebind_buttons()
	_set_rebind_status("Rebinding cancelled.", Color(0.72, 0.78, 0.88))
	if prev_act != "" and rebind_action_buttons.has(prev_act):
		var btn: Button = rebind_action_buttons[prev_act]
		if is_instance_valid(btn):
			btn.grab_focus()


func _finish_rebind_feedback(action: String, res: Dictionary, extra_note: String = "") -> void:
	var act_name: String = str(Globals.ACTION_SHORT_LABELS.get(action, action))
	var bound_str: String = Globals.format_device_binding(rebind_device_id, action)
	var swapped: String = str(res.get("swapped_action", ""))
	if swapped != "":
		var swap_name: String = str(Globals.ACTION_SHORT_LABELS.get(swapped, swapped))
		var msg: String = "Bound %s to %s (swapped with %s)." % [act_name, bound_str, swap_name]
		if extra_note != "":
			msg += " " + extra_note
		_set_rebind_status(msg, Color(1.0, 0.84, 0.32))
	else:
		var msg: String = "Bound %s to %s." % [act_name, bound_str]
		if extra_note != "":
			msg += " " + extra_note
		_set_rebind_status(msg, Color(0.55, 0.95, 0.65))

	listening_action = ""
	_refresh_rebind_buttons()
	update_ui()
	_play_ui_sound("Blip2")
	if rebind_action_buttons.has(action):
		var btn: Button = rebind_action_buttons[action]
		if is_instance_valid(btn):
			btn.grab_focus()


func _handle_rebind_modal_input(event: InputEvent) -> void:
	# While actively listening for a new key or button/trigger
	if listening_action != "":
		var is_kb: bool = Globals.is_keyboard_device(rebind_device_id)

		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			if not event.pressed or event.is_echo():
				return
			if Time.get_ticks_msec() < rebind_listen_ready_ms:
				return
			var keycode: int = int(event.physical_keycode) if event.physical_keycode != 0 else int(event.keycode)
			if keycode == KEY_ESCAPE:
				_cancel_listening()
				return
			if is_kb and keycode > 0:
				var target_action: String = listening_action
				var res: Dictionary = Globals.set_keyboard_binding(rebind_device_id, target_action, keycode)
				if res.get("changed", false):
					var note: String = ""
					var other_kb: int = Globals.DEVICE_KEYBOARD_2 if rebind_device_id == Globals.DEVICE_KEYBOARD_1 else Globals.DEVICE_KEYBOARD_1
					if Globals.player_devices.has(other_kb):
						var other_map: Dictionary = Globals.get_keyboard_bindings(other_kb)
						for oact in Globals.KEYBOARD_ACTIONS:
							if int(other_map.get(oact, 0)) == keycode:
								note = "(Also used by %s)" % Globals.get_device_display_name(other_kb)
								break
					_finish_rebind_feedback(target_action, res, note)
			return

		if event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
			if not event.pressed or event.is_echo():
				return
			if Time.get_ticks_msec() < rebind_listen_ready_ms:
				return
			if not is_kb and event.device == rebind_device_id:
				if event.button_index == JOY_BUTTON_START:
					_cancel_listening()
					return
				if event.button_index == JOY_BUTTON_GUIDE:
					return
				var target_action: String = listening_action
				var res: Dictionary = Globals.set_joypad_binding(
					rebind_device_id,
					target_action,
					{"type": "button", "code": int(event.button_index)}
				)
				if res.get("changed", false):
					_finish_rebind_feedback(target_action, res)
			return

		if event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
			if not is_kb and event.device == rebind_device_id:
				if event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT:
					if event.axis_value < 0.25:
						rebind_trigger_armed[event.axis] = true
					elif event.axis_value > 0.65 and bool(rebind_trigger_armed.get(event.axis, false)):
						if Time.get_ticks_msec() < rebind_listen_ready_ms:
							return
						var target_action: String = listening_action
						var res: Dictionary = Globals.set_joypad_binding(
							rebind_device_id,
							target_action,
							{"type": "axis", "code": int(event.axis)}
						)
						if res.get("changed", false):
							_finish_rebind_feedback(target_action, res)
			return

		return

	# Modal is open, NOT listening: handle clean close & isolate other controllers
	if event is InputEventKey and event.pressed and not event.is_echo():
		var ev_code: int = int(event.physical_keycode) if event.physical_keycode != 0 else int(event.keycode)
		if ev_code == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_rebind_modal()
			return

	if event is InputEventJoypadButton and event.pressed and not event.is_echo():
		if rebind_device_id >= 0 and event.device != rebind_device_id:
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_B or event.button_index == JOY_BUTTON_START:
			get_viewport().set_input_as_handled()
			_close_rebind_modal()
			return

	if event is InputEventJoypadMotion:
		if rebind_device_id >= 0 and event.device != rebind_device_id:
			get_viewport().set_input_as_handled()
			return


func _on_rebind_reset_pressed() -> void:
	listening_action = ""
	Globals.reset_device_bindings(rebind_device_id)
	_refresh_rebind_buttons()
	update_ui()
	_set_rebind_status("Reset %s controls to defaults." % Globals.get_device_display_name(rebind_device_id), Color(0.56, 0.86, 1.0))
	_play_ui_sound("Blip2")


func _close_rebind_modal() -> void:
	listening_action = ""
	rebind_slot_idx = -1
	rebind_device_id = -1
	rebind_action_buttons.clear()
	rebind_trigger_armed.clear()
	rebind_status_label = null
	if rebind_overlay != null and is_instance_valid(rebind_overlay):
		rebind_overlay.queue_free()
	rebind_overlay = null


func _on_clear_pressed() -> void:
	_close_rebind_modal()
	Globals.player_devices.clear()
	Globals.player_teams.clear()
	Globals.player_auto_swap.clear()
	Globals.player_auto_stick.clear()
	joy_axis_state.clear()
	_play_ui_sound("Blip1")
	update_ui()


func _on_back_pressed() -> void:
	_close_rebind_modal()
	get_tree().change_scene_to_file("res://menu/main_menu.tscn")
