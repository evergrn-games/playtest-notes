extends Node
## Playtest Notes (autoload "PlaytestNotes").
##
## Press the notes button and say (VR) or type (desktop) what you think. Each note is written to
## user://playtest_notes/notes.txt with the play time, the scene, where you stood, which way you
## faced and the nearest named thing. While notes are on, a screenshot of what you were looking at
## is saved every few seconds (shot_NNN.jpg); each note names the latest one.
##
## Buttons: the "playtest_notes_toggle" input action (F9 by default) and, in VR, the left
## thumbstick click (settings playtest_notes/xr_hand and playtest_notes/xr_button).
## On Android / Quest the speech is recognised offline by Vosk (bin/*.aar). Elsewhere a text box
## opens instead.
##
## By default it only runs in debug builds, so it can't slip into a store build by accident.
## Set playtest_notes/in_release_builds to take notes in a release build (and remember to unset it).

signal toggled(on: bool)
signal note_added(line: String)

const DEFAULTS := {
	"in_release_builds": false,
	"folder": "user://playtest_notes",
	"shot_interval": 2.5,
	"shot_width": 960,
	"xr_hand": "left_hand",
	"xr_button": "primary_click",
	"nearby_groups": ["playtest_notes"],
	"nearby_range": 6.0,
	"pause_while_typing": true,
}
const ACTION := "playtest_notes_toggle"
const MIC := "android.permission.RECORD_AUDIO"
const SPEECH := "PlaytestNotesSpeech"

## Optional: a function returning extra words for each note's "where" (for example
## func(): return "level 3, boss fight"). Set it from your game: PlaytestNotes.context = ...
var context: Callable
## Switched off: nothing is written to disk (handy for tests and automated runs).
var writing := true
## Switched off: no screenshots.
var shots := true

var enabled := false  # false in release builds unless in_release_builds is set
var on := false
var count := 0  # notes this run
var last := ""  # the last line written
var speech_ready := false

var _speech: Object
var _loading := false
var _session := false
var _shot_n := 0
var _shot_at := -1000.0
var _xr_tracker: XRPositionalTracker
var _label3d: Label3D
var _hud: CanvasLayer
var _hud_label: Label
var _box: LineEdit
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _spy: SubViewport
var _spy_cam: Camera3D


static func setting(name: String) -> Variant:
	return ProjectSettings.get_setting("playtest_notes/" + name, DEFAULTS[name])


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = OS.is_debug_build() or bool(setting("in_release_builds"))
	if not enabled:
		set_process(false)
		set_process_input(false)
		return
	_ensure_action()
	XRServer.tracker_added.connect(func(_n: StringName, _t: int) -> void: _hook_xr())
	_hook_xr()
	if Engine.has_singleton(SPEECH):
		_speech = Engine.get_singleton(SPEECH)
		_speech.connect("ready", _on_speech_ready)
		_speech.connect("partial", _on_partial)
		_speech.connect("result", _on_result)
		_speech.connect("error", func(e: String) -> void: print("PLAYNOTE speech error: ", e))
		get_tree().on_request_permissions_result.connect(_on_permission)
	_selftest()


## True where notes are spoken (Android with the speech plugin); false where they're typed.
func has_speech() -> bool:
	return _speech != null


# --- on and off ------------------------------------------------------------------------

func toggle() -> void:
	set_on(not on)


func set_on(value: bool) -> void:
	if not enabled or value == on:
		return
	on = value
	if on and not _session:
		_session = true
		_write("\n=== notes, %s, %s ===" % [Time.get_datetime_string_from_system(false, true), ProjectSettings.get_setting("application/config/name", "")])
	print("PLAYNOTE ", "on" if on else "off")
	if on:
		_shot_at = -1000.0
		_shoot()
	if has_speech():
		if on:
			_start_listening()
		else:
			_speech.stop()
		_show("● NOTES ON\nsay what you think" if on else "notes off (%d taken)" % count)
	else:
		_typing(on)
		_show("● NOTES ON\ntype, Enter to save, Esc to close" if on else "notes off (%d taken)" % count)
	_buzz()
	toggled.emit(on)
	if not on:
		get_tree().create_timer(2.0, true, false, true).timeout.connect(func() -> void:
			if not on:
				_hide_label())


## Writes a note (what the speech recogniser or the text box calls; you can call it too).
func add_note(text: String) -> void:
	text = text.strip_edges()
	if text == "" or not enabled:
		return
	count += 1
	last = "[%s] %s | %s" % [_clock(), _where(), text]
	_write(last)
	print("PLAYNOTE ", last)
	if on:
		_show("● NOTES ON\n✓ " + text.right(70))
	note_added.emit(last)


func _input(event: InputEvent) -> void:
	if InputMap.has_action(ACTION) and event.is_action_pressed(ACTION) and not event.is_echo():
		get_viewport().set_input_as_handled()
		toggle()


func _process(_delta: float) -> void:
	if on and (has_speech() or _in_xr()):
		_shoot()


func _ensure_action() -> void:
	if InputMap.has_action(ACTION):
		return
	InputMap.add_action(ACTION)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F9
	InputMap.action_add_event(ACTION, ev)


# --- VR button -----------------------------------------------------------------------------

func _hook_xr() -> void:
	var t := XRServer.get_tracker(StringName(setting("xr_hand"))) as XRPositionalTracker
	if t == null or t == _xr_tracker:
		return
	_xr_tracker = t
	t.button_pressed.connect(func(button: String) -> void:
		if button == str(setting("xr_button")):
			toggle())


func _buzz() -> void:
	if not _in_xr():
		return
	var iface := XRServer.primary_interface
	if iface:
		iface.trigger_haptic_pulse("haptic", StringName(setting("xr_hand")), 0.0, 0.6 if on else 0.3, 0.12, 0.0)


func _in_xr() -> bool:
	return get_viewport().use_xr


# --- speech (Android / Quest) ------------------------------------------------------------

func _start_listening() -> void:
	if speech_ready:
		_speech.listen()
		return
	if _loading:
		return
	if OS.request_permission(MIC):
		_load_model()
	else:
		_show("● NOTES ON\nallow the microphone, then try again")
		var t := Timer.new()  # the answer doesn't always come back, so keep checking
		t.wait_time = 1.5
		t.autostart = true
		t.timeout.connect(func() -> void:
			if MIC in OS.get_granted_permissions():
				t.queue_free()
				_load_model())
		add_child(t)


func _load_model() -> void:
	if _loading or speech_ready:
		return
	_loading = true
	print("PLAYNOTE microphone allowed; loading the speech model")
	_speech.load_model()


func _on_permission(permission: String, granted: bool) -> void:
	if permission.ends_with("RECORD_AUDIO") and granted:
		_load_model()


func _on_speech_ready() -> void:
	speech_ready = true
	_loading = false
	print("PLAYNOTE speech ready")
	if on:
		_speech.listen()
		_show("● NOTES ON\nsay what you think")


func _on_partial(json: String) -> void:
	var d = JSON.parse_string(json)
	if on and d is Dictionary and str(d.get("partial", "")) != "":
		_show("● NOTES ON\n" + str(d.partial).right(70))
		_shoot()


func _on_result(json: String) -> void:
	var d = JSON.parse_string(json)
	if on and d is Dictionary:
		add_note(str(d.get("text", "")))


# --- typing (desktop) ------------------------------------------------------------------------

func _typing(open: bool) -> void:
	_ensure_hud()
	if open:
		_box.text = ""
		_box.visible = true
		_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_box.grab_focus()
		if bool(setting("pause_while_typing")):
			_was_paused = get_tree().paused
			get_tree().paused = true
	else:
		if _box.text.strip_edges() != "":
			add_note(_box.text)
		_box.visible = false
		_box.release_focus()
		Input.mouse_mode = _mouse_mode
		if bool(setting("pause_while_typing")):
			get_tree().paused = _was_paused


func _on_box_submitted(text: String) -> void:
	add_note(text)
	_box.text = ""


func _on_box_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_box.accept_event()
		set_on(false)


func _ensure_hud() -> void:
	if _hud:
		return
	_hud = CanvasLayer.new()
	_hud.layer = 128
	add_child(_hud)
	_hud_label = Label.new()
	_hud_label.position = Vector2(16, 12)
	_hud_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_label.add_theme_constant_override("outline_size", 6)
	_hud_label.visible = false
	_hud.add_child(_hud_label)
	_box = LineEdit.new()
	_box.placeholder_text = "Type a note, Enter to save"
	_box.anchor_left = 0.0
	_box.anchor_right = 1.0
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = 16
	_box.offset_right = -16
	_box.offset_top = -56
	_box.offset_bottom = -16
	_box.visible = false
	_box.keep_editing_on_text_submit = true
	_box.text_submitted.connect(_on_box_submitted)
	_box.gui_input.connect(_on_box_input)
	_hud.add_child(_box)


# --- showing what's happening -------------------------------------------------------------

func _show(text: String) -> void:
	var cam := get_viewport().get_camera_3d()
	if _in_xr() and cam:
		if _label3d == null or not is_instance_valid(_label3d) or _label3d.get_parent() != cam:
			if _label3d and is_instance_valid(_label3d):
				_label3d.queue_free()
			_label3d = Label3D.new()
			_label3d.font_size = 28
			_label3d.outline_size = 8
			_label3d.pixel_size = 0.0007
			_label3d.modulate = Color(1.0, 0.45, 0.4)
			_label3d.no_depth_test = true
			_label3d.render_priority = 10
			_label3d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_label3d.width = 520
			_label3d.position = Vector3(0, -0.13, -0.5)
			cam.add_child(_label3d)
		_label3d.text = text
		_label3d.visible = true
	else:
		_ensure_hud()
		_hud_label.text = text
		_hud_label.visible = true


func _hide_label() -> void:
	if _label3d and is_instance_valid(_label3d):
		_label3d.visible = false
	if _hud_label:
		_hud_label.visible = false


# --- where you are ---------------------------------------------------------------------------

func _clock() -> String:
	var s := int(Time.get_ticks_msec() / 1000.0)
	return "%02d:%02d" % [int(s / 60.0), s % 60]


func _where() -> String:
	var parts := PackedStringArray()
	var scene := get_tree().current_scene
	if scene:
		parts.append(scene.scene_file_path.get_file().get_basename() if scene.scene_file_path != "" else str(scene.name))
	if context.is_valid():
		var extra := str(context.call())
		if extra != "":
			parts.append(extra)
	var cam3 := get_viewport().get_camera_3d()
	var at := Vector3.INF
	if cam3:
		at = cam3.global_position
		var f := -cam3.global_basis.z
		parts.append("at (%.1f, %.1f, %.1f)" % [at.x, at.y, at.z])
		parts.append("facing (%.1f, %.1f, %.1f)" % [f.x, f.y, f.z])
	else:
		var cam2 := get_viewport().get_camera_2d()
		if cam2:
			parts.append("at (%.0f, %.0f)" % [cam2.global_position.x, cam2.global_position.y])
	if _shot_n > 0:
		parts.append("shot_%03d" % _shot_n)
	if cam3:
		var near := _nearest(at)
		if near != "":
			parts.append("near " + near)
	return ", ".join(parts)


func _nearest(at: Vector3) -> String:
	var best := ""
	var best_d := float(setting("nearby_range"))
	for g in setting("nearby_groups"):
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or not (n as Node3D).is_visible_in_tree():
				continue
			var d := (n as Node3D).global_position.distance_to(at)
			if d < best_d:
				best_d = d
				var title := str(n.get_meta("note_name", n.name))
				best = "%s (%.1f m)" % [title, d]
	return best


# --- screenshots ----------------------------------------------------------------------------

func _shoot() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not shots or not writing or now - _shot_at < float(setting("shot_interval")):
		return
	_shot_at = now
	_shot_n += 1
	var n := _shot_n
	var img := await snap()
	if img:
		var dir := str(setting("folder"))
		DirAccess.make_dir_recursive_absolute(dir)
		img.save_jpg("%s/shot_%03d.jpg" % [dir, n], 0.8)


## One frame of what the player sees. In VR the main viewport's picture can't be read back (the
## eyes are drawn straight to the headset), so a small second camera is put where the head is
## and draws a single frame. On a flat screen it's the screen itself.
func snap() -> Image:
	var width := int(setting("shot_width"))
	if not _in_xr():
		# The notes' own text and box are hidden for the frame the picture is taken.
		var hud_was := _hud != null and _hud.visible
		if _hud:
			_hud.visible = false
		await RenderingServer.frame_post_draw
		var screen := get_viewport().get_texture().get_image()
		if _hud:
			_hud.visible = hud_was or _hud.visible
		if screen == null or screen.is_empty():
			return null
		if screen.get_width() > width:
			screen.resize(width, int(width * float(screen.get_height()) / screen.get_width()), Image.INTERPOLATE_BILINEAR)
		return screen
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return null
	if _spy == null:
		_spy = SubViewport.new()
		_spy.size = Vector2i(width, int(width * 9.0 / 16.0))
		_spy.use_xr = false
		_spy.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_spy.msaa_3d = Viewport.MSAA_DISABLED
		_spy.world_3d = get_viewport().find_world_3d()
		add_child(_spy)
		_spy_cam = Camera3D.new()
		_spy_cam.fov = 85.0
		_spy_cam.near = 0.05
		_spy_cam.far = 300.0
		_spy.add_child(_spy_cam)
		_spy_cam.current = true
	_spy.world_3d = get_viewport().find_world_3d()
	_spy_cam.global_transform = eye.global_transform
	_spy.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _spy.get_texture().get_image()
	if img == null or img.is_empty():
		return null
	return img


## How bright a picture is, 0 to 1 (a black one is 0).
static func brightness(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 18:
		for x in 32:
			sum += small.get_pixel(x, y).get_luminance()
	return sum / (32.0 * 18.0)


## With a file called `selftest` in the notes folder, a picture is taken by itself 10 seconds
## after start and its brightness logged, to check screenshots on a headset nobody is wearing:
##   adb shell run-as <your.package> touch files/playtest_notes/selftest
func _selftest() -> void:
	var dir := str(setting("folder"))
	if not FileAccess.file_exists(dir + "/selftest"):
		return
	await get_tree().create_timer(10.0).timeout
	var img := await snap()
	if img == null:
		print("PLAYNOTE selftest no picture")
		return
	img.save_jpg(dir + "/selftest.jpg", 0.8)
	print("PLAYNOTE selftest %dx%d brightness %.3f" % [img.get_width(), img.get_height(), brightness(img)])


# --- the file ---------------------------------------------------------------------------------

func notes_path() -> String:
	return str(setting("folder")) + "/notes.txt"


func _write(line: String) -> void:
	if not writing:
		return
	DirAccess.make_dir_recursive_absolute(str(setting("folder")))
	var path := notes_path()
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(line)
	f.close()
