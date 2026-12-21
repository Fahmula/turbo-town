class_name Hud
extends CanvasLayer
## In-game overlay: speedometer (with the fuel gauge), controls help,
## location toasts, stunt popups, the "flip your car" hint and the
## interaction prompt ("F  Get in the van").
## Built in code so it has no layout files. On foot the speedometer and damage
## readout hide and the maps follow the character (set_on_foot); in a plane
## or helicopter the speedometer shows the height and engine power, the help
## shows the flying controls and warnings come up (too slow, pull up,
## turning back).
## In split-screen each player has their own HUD in their half of the screen,
## in a compact layout (set_compact) with a "P1" / "P2" chip and the other
## player marked on the maps.

@export var vehicle: Vehicle

const FOOT_HELP_TEXT := """[b]ON FOOT[/b]
[color=#ffd54a]W A S D[/color]   walk / run
[color=#ffd54a]Shift[/color]   sprint     [color=#ffd54a]Ctrl[/color]   walk slowly
[color=#ffd54a]Space[/color]   jump
[color=#ffd54a]F[/color]   get in a vehicle (walk up to it)
      or flip one back onto its wheels
      at a pump: grab the nozzle, fill up
[color=#ffd54a]V[/color]   garage: pick a vehicle to drive
[color=#ffd54a]1 - 9 / Tab[/color]   teleport (your vehicle comes too)
[color=#ffd54a]Mouse[/color]   look around     [color=#ffd54a]C[/color]   camera distance
[color=#ffd54a]G[/color]   traffic on/off     [color=#ffd54a]M[/color]   map
[color=#ffd54a]H / F1[/color]   hide this help     [color=#ffd54a]Esc[/color]   menu"""

const HELP_TEXT := """[b]CONTROLS[/b]
[color=#ffd54a]W / S[/color]   gas / brake + reverse
[color=#ffd54a]A / D[/color]   steer
[color=#ffd54a]Space[/color]   handbrake (drift!)
[color=#ffd54a]In the air[/color]   A/D spin,
      Space + W/S flip, Space + A/D barrel roll
[color=#ffd54a]R[/color]   flip car upright
[color=#ffd54a]F[/color]   get out
[color=#ffd54a]V[/color]   garage: vehicle, paint, wheels
[color=#ffd54a]P[/color]   instant replay
[color=#ffd54a]Backspace[/color]   back to spawn point
[color=#ffd54a]1 - 9 / Tab[/color]   teleport: City, Highway, Stunt Park,
      Mountain, Dirt Fields, Beach, Airfield, Harbour, Lighthouse
[color=#ffd54a]C[/color]   camera view     [color=#ffd54a]Q[/color]   look back
[color=#ffd54a]Mouse[/color]   look around
[color=#ffd54a]T[/color]   assists on/off (drift mode)
[color=#ffd54a]G[/color]   traffic on/off     [color=#ffd54a]M[/color]   map
[color=#ffd54a]E[/color]   horn     [color=#ffd54a]U[/color]   km/h / mph
[color=#ffd54a]H / F1[/color]   hide this help     [color=#ffd54a]Esc[/color]   menu"""

const FLIGHT_HELP_TEXT := """[b]FLYING[/b]
[color=#ffd54a]Shift[/color]   full power (hold)
      let go and it cruises by itself
[color=#ffd54a]Ctrl[/color]   slow down (brakes on the ground)
[color=#ffd54a]A / D[/color]   bank left / right, steer
[color=#ffd54a]S / W[/color]   nose up / nose down
      take off: full power, S at 80 km/h
      land: slow down low over the runway
[color=#ffd54a]hold S[/color]   loop!   [color=#ffd54a]Space + A / D[/color]   roll!
[color=#ffd54a]R[/color]   help! level the plane
[color=#ffd54a]F[/color]   get out (land and stop first)
[color=#ffd54a]V[/color]   garage     [color=#ffd54a]P[/color]   replay
[color=#ffd54a]1 - 9 / Tab[/color]   fly to a place (7 = runway)
[color=#ffd54a]C[/color]   camera     [color=#ffd54a]Q[/color]   look back
[color=#ffd54a]T[/color]   flying assists on/off
[color=#ffd54a]M[/color]   map     [color=#ffd54a]U[/color]   km/h / mph
[color=#ffd54a]H / F1[/color]   hide this help     [color=#ffd54a]Esc[/color]   menu"""

const HELI_HELP_TEXT := """[b]HELICOPTER[/b]
[color=#ffd54a]Shift[/color]   go up (hold)
[color=#ffd54a]Ctrl[/color]   go down (land: down onto the ground)
      let go of both and it stays at that height
[color=#ffd54a]W / S[/color]   fly forward / back
      let go and it stops in the air
[color=#ffd54a]A / D[/color]   turn left / right
[color=#ffd54a]Space + W / S[/color]   flip!   [color=#ffd54a]Space + A / D[/color]   roll!
[color=#ffd54a]R[/color]   help! stop and level out in the air
[color=#ffd54a]F[/color]   get out (land first)
[color=#ffd54a]V[/color]   garage     [color=#ffd54a]P[/color]   replay
[color=#ffd54a]1 - 9 / Tab[/color]   fly to a place (7 = helipad)
[color=#ffd54a]C[/color]   camera     [color=#ffd54a]Q[/color]   look back
[color=#ffd54a]T[/color]   flying assists on/off
[color=#ffd54a]M[/color]   map     [color=#ffd54a]U[/color]   km/h / mph
[color=#ffd54a]H / F1[/color]   hide this help     [color=#ffd54a]Esc[/color]   menu"""

const ROADSTER_HELP_TEXT := """[b]FLYING ROADSTER[/b]
[color=#ffd54a]W / S[/color]   gas / brake + reverse
[color=#ffd54a]A / D[/color]   steer     [color=#ffd54a]Space[/color]   handbrake
[color=#ffd54a]Shift by a wall[/color]   grab it and drive up it,
      over the roof, under a ceiling
[color=#ffd54a]R on a wall[/color]   let go     [color=#ffd54a]Reverse[/color]   back down
[color=#ffd54a]Ctrl[/color]   BOOST! (the rear thrusters)
[color=#ffd54a]Shift[/color]   thrusters: take off, go up (hold)
      let go and it stays at that height
[color=#ffd54a]Flying[/color]   W forward, S down, A / D turn,
      Space + W/S flip, Space + A/D barrel roll
[color=#ffd54a]R[/color]   help!     [color=#ffd54a]F[/color]   get out (on the ground)
[color=#ffd54a]V[/color]   garage     [color=#ffd54a]P[/color]   replay
[color=#ffd54a]1 - 9 / Tab[/color]   teleport
[color=#ffd54a]C[/color]   camera     [color=#ffd54a]Q[/color]   look back
[color=#ffd54a]M[/color]   map     [color=#ffd54a]U[/color]   km/h / mph
[color=#ffd54a]H / F1[/color]   hide this help     [color=#ffd54a]Esc[/color]   menu"""

var speedometer: Speedometer
var minimap: Minimap
var big_map: BigMap
var _help: PanelContainer
var _toast: Label
var _toast_time := 0.0
var _popup: Label
var _popup_time := 0.0
var _hint: Label
var _help_timer := 14.0
var _damage_label: Label
var _damage: VehicleDamage
var _height_label: Label
var _score_label: Label
var _combo_box: VBoxContainer
var _combo_lines: Array[Label] = []
var _combo_total: Label
var _combo_fade := 0.0
var _race_label: Label
var _tip: Label
var _chip: PanelContainer
var _chip_label: Label
var _help_text: RichTextLabel
var _prompt_box: PanelContainer
var _prompt_key: Label
var _prompt_label: Label
var _prompt := ""
var _temp_prompt := ""
var _temp_prompt_time := 0.0
## The flying roadster's "LB  Grab the wall" (Roadster.grab_prompt): over the
## reminder prompts, under the real ones.
var _grab_prompt := ""
## Last input came from a gamepad (prompts show its buttons).
var using_pad := false
## The player's input (which device they use); null = watch every event.
var input: PlayerInput
## Split-screen layout: smaller gauges, smaller (still >= 18 px) text.
var compact := false
var on_foot := false
## Flying a plane or helicopter (set_flying): flight readouts, help and
## warnings.
var flying := false
## ... and it's a helicopter (its own help and warnings).
var heli := false
## Riding along in the other player's vehicle: its gauges, but no "press R"
## hint (the driver does that).
var passenger := false
## Set by Game: true while the plane is being turned back to the island.
var turning_back := false
## Set by Game: shows its status line while a race is on.
var race: RaceManager


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	speedometer = Speedometer.new()
	speedometer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speedometer.size = Vector2(260, 260)
	speedometer.position = Vector2(-280, -280)
	root.add_child(speedometer)

	_help = _make_panel()
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.custom_minimum_size = Vector2(360, 0)
	rt.add_theme_font_size_override("normal_font_size", 17)
	rt.add_theme_font_size_override("bold_font_size", 20)
	rt.text = HELP_TEXT
	_help_text = rt
	_help.add_child(rt)
	_help.position = Vector2(20, 20)
	root.add_child(_help)

	_toast = _make_label(40, Color(1, 1, 1))
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position = Vector2(-300, 40)
	_toast.size = Vector2(600, 60)
	root.add_child(_toast)

	_popup = _make_label(54, Color(1.0, 0.85, 0.25))
	_popup.set_anchors_preset(Control.PRESET_CENTER)
	_popup.position = Vector2(-400, -200)
	_popup.size = Vector2(800, 80)
	root.add_child(_popup)

	_hint = _make_label(30, Color(1, 1, 1))
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-400, -140)
	_hint.size = Vector2(800, 50)
	_hint.text = "Upside down? Press R to flip your car!"
	_hint.visible = false
	root.add_child(_hint)

	# Interaction prompt: a key cap (keyboard key or gamepad button) + what it does.
	_prompt_box = _make_panel()
	_prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_box.offset_top = -216.0
	_prompt_box.offset_bottom = -216.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.add_child(row)
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", UiKit.box(UiKit.ACCENT, 8, 4))
	cap.custom_minimum_size = Vector2(38, 38)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cap)
	_prompt_key = UiKit.label("F", 24, UiKit.DARK_TEXT)
	_prompt_key.add_theme_constant_override("outline_size", 0)
	cap.add_child(_prompt_key)
	_prompt_label = _make_label(26, Color.WHITE)
	row.add_child(_prompt_label)
	_prompt_box.visible = false
	root.add_child(_prompt_box)

	_damage_label = _make_label(18, Color(1, 0.75, 0.6))
	_damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_damage_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_damage_label.position = Vector2(-280, -312)
	_damage_label.size = Vector2(250, 30)
	root.add_child(_damage_label)
	if vehicle:
		_damage = vehicle.get_node_or_null("Damage") as VehicleDamage
	# Flying: the height above the ground, just above the speedometer.
	_height_label = _make_label(26, Color(0.55, 0.9, 1.0))
	_height_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_height_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_height_label.position = Vector2(-280, -318)
	_height_label.size = Vector2(250, 36)
	_height_label.visible = false
	root.add_child(_height_label)

	var race_panel := _make_panel()
	race_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	race_panel.position = Vector2(-330, 100)
	race_panel.custom_minimum_size = Vector2(660, 0)
	_race_label = _make_label(28, Color(1, 1, 1))
	race_panel.add_child(_race_label)
	race_panel.visible = false
	root.add_child(race_panel)

	_score_label = _make_label(24, Color(1, 1, 1, 0.9))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-320, 16)
	_score_label.size = Vector2(300, 36)
	root.add_child(_score_label)
	set_score(0)

	# Current stunt combo: the tricks so far and the running total.
	_combo_box = VBoxContainer.new()
	_combo_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_combo_box.position = Vector2(28, 20)
	_combo_box.size = Vector2(460, 190)
	_combo_box.alignment = BoxContainer.ALIGNMENT_END
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_combo_box)
	for i in 4:
		var l := _make_label(22, Color(1, 1, 1))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_combo_box.add_child(l)
		_combo_lines.append(l)
	_combo_total = _make_label(34, Color(1.0, 0.85, 0.25))
	_combo_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_combo_box.add_child(_combo_total)
	_combo_box.modulate.a = 0.0

	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.position = Vector2(20, -250)
	minimap.size = Vector2(230, 230)
	minimap.target = vehicle
	root.add_child(minimap)

	var tip := _make_label(15, Color(1, 1, 1, 0.6))
	tip.text = "H = help"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tip.position = Vector2(262, -34)
	root.add_child(tip)
	_tip = tip

	# Split-screen: which player this half belongs to.
	_chip = PanelContainer.new()
	_chip.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PANEL_BG, 0.8), 10, 6))
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.position = Vector2(12, 10)
	_chip_label = UiKit.label("P1", 24, Color.WHITE)
	_chip_label.add_theme_constant_override("outline_size", 0)
	_chip.add_child(_chip_label)
	_chip.visible = false
	root.add_child(_chip)

	big_map = BigMap.new()
	big_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	big_map.visible = false
	big_map.target = vehicle
	root.add_child(big_map)


func _make_panel() -> PanelContainer:
	return UiKit.hud_panel()


func _make_label(font_size: int, col: Color) -> Label:
	return UiKit.hud_label(font_size, col)


## Flying: height and power on the speedometer, and the warning line.
func _flight_readouts(plane: Aircraft) -> void:
	var mph := speedometer.use_mph
	_height_label.text = "HEIGHT  %d %s" % [roundi(plane.altitude * (3.28084 if mph else 1.0)), "ft" if mph else "m"]
	speedometer.rpm_fraction = plane.throttle
	speedometer.assists_on = true
	var r := "Y" if using_pad else "R"
	var warn := ""
	var h := plane as Helicopter
	if plane.upside_down_time > 1.5:
		warn = "Upside down? Press %s to flip it over!" % r
	elif h and h.on_ground and h.engine_running and h.rotor < 0.85 and not passenger:
		warn = "Starting the rotor..."
	elif plane.stall_warning > 0.6:
		warn = "TOO SLOW! Push the nose down"
	elif not plane.on_ground and plane.vertical_speed < -6.0 and plane.altitude < -plane.vertical_speed * 3.0:
		warn = "PULL UP!"
	elif turning_back:
		warn = "Turning back to the island"
	_hint.text = warn
	_hint.visible = warn != ""


## A boat's warnings: upside down, stuck on land, far out at sea.
func _boat_hints(boat: Boat) -> void:
	var r := "Y" if using_pad else "R"
	var warn := ""
	if passenger:
		warn = ""
	elif boat.upside_down_time > 1.5:
		warn = "Upside down? Press %s to flip it over!" % r
	elif boat.stuck_time > Boat.STRANDED_TIME:
		warn = "Stuck on land? Press %s to get back in the water!" % r
	elif turning_back:
		warn = "Turning back to the island"
	_hint.text = warn
	_hint.visible = warn != ""


## Gives the minimap and big map their picture and what to show on it
## (`stations`: the places to fill up, see Game._fuel_stations).
func setup_map(map: WorldMap, traffic: TrafficManager, spots: Array, stations: Array = []) -> void:
	minimap.set_map(map)
	minimap.traffic = traffic
	minimap.stations = stations
	big_map.set_map(map)
	big_map.traffic = traffic
	big_map.spots = spots
	big_map.stations = stations


func toggle_big_map() -> void:
	big_map.visible = not big_map.visible


## Points the speedometer, damage readout and maps at a different vehicle.
func set_vehicle(v: Vehicle) -> void:
	vehicle = v
	if not on_foot:
		minimap.target = v
		big_map.target = v
	minimap.car = v if on_foot else null
	big_map.car = v if on_foot else null
	_damage = v.get_node_or_null("Damage") as VehicleDamage if v else null


## On foot: no speedometer or damage readout, the maps follow `character`
## (heading-up with `camera`) and mark where the vehicle is; the help shows
## the on-foot controls.
func set_on_foot(foot: bool, character: Node3D = null, camera: Camera3D = null) -> void:
	on_foot = foot
	speedometer.visible = not foot
	_damage_label.visible = not foot
	_height_label.visible = flying and not foot
	_hint.visible = false
	minimap.target = character if foot else vehicle
	minimap.heading = camera if foot else null
	big_map.target = character if foot else vehicle
	minimap.car = vehicle if foot else null
	big_map.car = vehicle if foot else null
	_help_text.text = FOOT_HELP_TEXT if foot else _vehicle_help()
	_temp_prompt = ""
	_refresh_prompt()


## In a plane or helicopter (`is_heli`), or not: the speedometer shows the
## height and the power, the help shows the flying controls.
func set_flying(on: bool, is_heli := false) -> void:
	flying = on
	heli = on and is_heli
	speedometer.flying = on
	_height_label.visible = on and not on_foot
	_place_readouts()
	if not on_foot:
		_help_text.text = _vehicle_help()


func _vehicle_help() -> String:
	if heli:
		return HELI_HELP_TEXT
	if vehicle is Roadster:
		return ROADSTER_HELP_TEXT
	return FLIGHT_HELP_TEXT if flying else HELP_TEXT


## The interaction prompt ("Get in the van"); "" hides it.
func show_prompt(text: String) -> void:
	_prompt = text
	_refresh_prompt()


## A reminder prompt that goes away by itself (unless a real one is showing).
func show_prompt_for(text: String, seconds: float) -> void:
	_temp_prompt = text
	_temp_prompt_time = seconds
	_refresh_prompt()


func prompt_text() -> String:
	return _prompt if _prompt != "" else _temp_prompt


func _refresh_prompt() -> void:
	var text := prompt_text()
	var key := "B" if using_pad else "F"
	var fade := clampf(_temp_prompt_time / 0.5, 0.0, 1.0)
	if _prompt != "":
		fade = 1.0
	elif _grab_prompt != "":
		text = _grab_prompt
		key = "LB" if using_pad else "Shift"
		fade = 1.0
	_prompt_box.visible = text != ""
	_prompt_label.text = text
	_prompt_key.text = key
	_prompt_box.modulate.a = fade
	# Re-centre on the anchor (the box grows with the text).
	var w := _prompt_box.get_combined_minimum_size().x
	_prompt_box.offset_left = -w * 0.5
	_prompt_box.offset_right = w * 0.5


func _input(event: InputEvent) -> void:
	if input:
		return  # the LocalPlayer keeps track (_process)
	var pad := using_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != using_pad:
		using_pad = pad
		_refresh_prompt()


func toggle_help() -> void:
	if compact:
		# No room for it in half a screen: the menu has the controls.
		show_toast("Controls: pause menu > CONTROLS", 3.0)
		return
	_help.visible = not _help.visible
	_help_timer = -1.0


static func format_points(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func set_score(points: int) -> void:
	_score_label.text = "SCORE %s" % format_points(points)


## Shows the stunt combo in progress (empty `tricks` hides it after a moment).
func show_combo(tricks: Array, multiplier: int, total: int) -> void:
	if tricks.is_empty():
		_combo_fade = 0.6
		return
	var first := maxi(tricks.size() - _combo_lines.size(), 0)
	for i in _combo_lines.size():
		var k := first + i
		if k < tricks.size():
			var t: Array = tricks[k]
			_combo_lines[i].text = "%s  +%s" % [t[0], format_points(t[1])]
			_combo_lines[i].modulate.a = 1.0 if k == tricks.size() - 1 else 0.75
		else:
			_combo_lines[i].text = ""
	_combo_total.text = "x%d   %s" % [multiplier, format_points(total)] if multiplier > 1 else format_points(total)
	_combo_box.modulate.a = 1.0
	_combo_fade = 0.0


## Shows the controls help, hiding it again after `seconds`.
func show_help_for(seconds: float) -> void:
	if compact:
		return
	_help.visible = true
	_help_timer = seconds


func show_toast(text: String, duration := 2.5) -> void:
	_toast.text = text
	_toast_time = duration
	_toast.modulate.a = 1.0


func show_popup(text: String, duration := 1.8, color := Color(1.0, 0.85, 0.25)) -> void:
	_popup.add_theme_color_override("font_color", color)
	_popup.text = text
	_popup_time = duration
	_popup.modulate.a = 1.0
	_popup.scale = Vector2(1.25, 1.25)
	_popup.pivot_offset = _popup.size * 0.5


func _process(dt: float) -> void:
	if input and input.using_pad != using_pad:
		using_pad = input.using_pad
		_refresh_prompt()
	if _help_timer > 0.0:
		_help_timer -= dt
		if _help_timer <= 0.0:
			_help.visible = false
	_toast_time -= dt
	_toast.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
	_popup_time -= dt
	_popup.modulate.a = clampf(_popup_time / 0.4, 0.0, 1.0)
	_popup.scale = _popup.scale.lerp(Vector2.ONE, 1.0 - exp(-10.0 * dt))
	if _combo_fade > 0.0:
		_combo_fade -= dt
		_combo_box.modulate.a = clampf(_combo_fade / 0.6, 0.0, 1.0)

	var race_text := race.status_text() if race else ""
	_race_label.get_parent().visible = race_text != ""
	_race_label.text = race_text
	if _temp_prompt != "":
		_temp_prompt_time -= dt
		if _temp_prompt_time <= 0.0:
			_temp_prompt = ""
		_refresh_prompt()

	var grab := ""
	if vehicle is Roadster and not on_foot and not passenger:
		grab = (vehicle as Roadster).grab_prompt()
	if grab != _grab_prompt:
		_grab_prompt = grab
		_refresh_prompt()

	if vehicle == null or on_foot:
		return
	speedometer.speed_kmh = vehicle.speed_kmh
	speedometer.rpm_fraction = vehicle.engine_rpm / vehicle.redline_rpm
	speedometer.gear_text = "R" if vehicle.gear < 0 else ("F" if vehicle is Boat else str(vehicle.gear))
	speedometer.assists_on = vehicle.traction_control
	# The fuel gauge: the driver's (a passenger has none).
	var fuel := VehicleFuel.of(vehicle)
	speedometer.fuel_level = fuel.level if fuel and fuel.enabled and not passenger else -1.0
	speedometer.fuel_battery = fuel != null and fuel.is_battery()
	var plane := vehicle as Aircraft
	if flying and plane:
		_flight_readouts(plane)
	elif vehicle is Boat:
		_boat_hints(vehicle as Boat)
	else:
		_hint.text = "Upside down? Press R to flip your car!"
		_hint.visible = vehicle.upside_down_time > 1.5 and not passenger
	if _damage:
		var d := int(_damage.total_damage)
		_damage_label.text = "" if d <= 0 else "DAMAGE %d%%" % d


# --- Split-screen ---------------------------------------------------------------

## The other players to mark on the maps: [{"node": Node3D, "color": Color,
## "label": String}].
func set_friends(friends: Array[Dictionary]) -> void:
	minimap.friends = friends
	big_map.friends = friends


## Split-screen layout (`on`) for player `player_index`, or the normal one:
## the gauges shrink into the corners, text gets smaller (never under 18 px),
## the controls help stays in the menu and a chip says whose half this is.
func set_compact(on: bool, player_index := 0) -> void:
	compact = on
	var col: Color = LocalPlayer.COLORS[mini(player_index, LocalPlayer.COLORS.size() - 1)]
	_chip.visible = on
	_chip_label.text = "P%d" % (player_index + 1)
	_chip_label.add_theme_color_override("font_color", col)
	minimap.arrow_color = col
	big_map.arrow_color = col
	_tip.visible = not on
	if on:
		_help.visible = false
		_help_timer = -1.0
	# Gauges: scaled about their outer corner.
	var k := 0.62 if on else 1.0
	var margin := 12.0 if on else 20.0
	_put(speedometer, Vector2(-260.0 - margin, -260.0 - margin), Vector2(260, 260))
	speedometer.pivot_offset = Vector2(260, 260)
	speedometer.scale = Vector2(k, k)
	_put(minimap, Vector2(margin, -230.0 - margin), Vector2(230, 230))
	minimap.pivot_offset = Vector2(0, 230)
	minimap.scale = Vector2(k, k)
	_font(_toast, 28 if on else 40)
	_put(_toast, Vector2(-300, 8 if on else 40), Vector2(600, 44 if on else 60))
	_font(_popup, 40 if on else 54)
	_put(_popup, Vector2(-400, -110 if on else -200), Vector2(800, 60 if on else 80))
	_font(_hint, 22 if on else 30)
	_put(_hint, Vector2(-400, -86 if on else -140), Vector2(800, 36 if on else 50))
	_font(_prompt_label, 22 if on else 26)
	_prompt_box.offset_top = -132.0 if on else -216.0
	_prompt_box.offset_bottom = _prompt_box.offset_top
	_font(_score_label, 20 if on else 24)
	_put(_score_label, Vector2(-270 if on else -320, 8 if on else 16), Vector2(250 if on else 300, 30 if on else 36))
	for l in _combo_lines:
		_font(l, 18 if on else 22)
	_font(_combo_total, 26 if on else 34)
	_put(_combo_box, Vector2(16 if on else 28, -60 if on else 20), Vector2(380 if on else 460, 150 if on else 190))
	_place_readouts()


## The damage and flying height lines, just above the speedometer.
func _place_readouts() -> void:
	var top := 260.0 * speedometer.scale.y + (12.0 if compact else 20.0)
	_font(_damage_label, 18)
	_font(_height_label, 20 if compact else 26)
	_put(_height_label, Vector2(-280, -top - 38.0), Vector2(250, 36))
	_put(_damage_label, Vector2(-280, -top - (70.0 if flying else 32.0)), Vector2(250, 30))


## Places `c` at `pos` (from its anchor point), `size` big.
func _put(c: Control, pos: Vector2, size: Vector2) -> void:
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + size.x
	c.offset_bottom = pos.y + size.y


func _font(l: Label, font_size: int) -> void:
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", maxi(font_size / 6, 4))
