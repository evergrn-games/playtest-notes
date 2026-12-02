extends SceneTree
## Windowed check (needs a real renderer): godot --path . -s tests/test_window.gd
## Opens notes in the demo, checks the screenshot isn't black, and saves a picture of the
## open note box to tests/box.png.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0, true, false, true).timeout.connect(func() -> void:
		print("RESULT timed out")
		quit(1))
	var notes := root.get_node("PlaytestNotes")
	var dir: String = notes.setting("folder")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	change_scene_to_file("res://demo/demo.tscn")
	for i in 30:
		await process_frame
	notes.set_on(true)
	for i in 30:
		await process_frame
	var shot := Image.load_from_file(dir + "/shot_001.jpg")
	var ok := shot != null and not shot.is_empty()
	var b: float = notes.brightness(shot) if ok else 0.0
	print("shot %s brightness %.3f" % [str(shot.get_size()) if ok else "missing", b])
	notes._box.text = "the blue pillar should cast a longer shadow"
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tests/box.png")
	notes._box.text_submitted.emit(notes._box.text)
	notes.set_on(false)
	print(FileAccess.get_file_as_string(notes.notes_path()))
	var good := ok and b > 0.05
	print("RESULT ", "ok" if good else "failed")
	unload_current_scene()
	await process_frame
	quit(0 if good else 1)
