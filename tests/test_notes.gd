extends SceneTree
## Headless check: godot --headless --path . -s tests/test_notes.gd
## Loads the demo, takes typed notes through the public API and checks the notes file.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT timed out")
		quit(1))
	var notes := root.get_node("PlaytestNotes")
	check(notes != null, "autoload present")
	check(notes.enabled, "enabled in a debug run")
	var path: String = notes.notes_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	change_scene_to_file("res://demo/demo.tscn")
	await process_frame
	await process_frame
	var cam: Camera3D = current_scene.get_node("Camera3D")
	cam.position = Vector3(-3, 1.6, -2)
	check(not notes.has_speech(), "no speech plugin on desktop: typed notes")
	notes.set_on(true)
	for i in 4:
		await process_frame
	check(notes.on, "notes on")
	check(paused, "game paused while typing")
	notes.add_note("the red crate is too dark")
	notes._box.text = "unsaved text is saved on close"
	notes.set_on(false)
	check(not notes.on and not paused, "notes off, game unpaused")
	notes.add_note("   ")
	check(notes.count == 2, "two notes (blank ignored): %d" % notes.count)
	var text := FileAccess.get_file_as_string(path)
	print(text)
	check(text.contains("=== notes,"), "session header")
	check(text.contains("demo, demo room, at (-3.0, 1.6, -2.0)"), "scene, context and position")
	check(text.contains("near Red crate (2.3 m)"), "nearest named thing")
	check(text.contains("| the red crate is too dark"), "first note text")
	check(text.contains("| unsaved text is saved on close"), "text in the box saved on close")
	notes.writing = false
	notes.add_note("not written")
	check(not FileAccess.get_file_as_string(path).contains("not written"), "writing off writes nothing")
	print("RESULT ", "ok" if fails == 0 else "%d failed" % fails)
	unload_current_scene()
	await process_frame
	quit(fails)
