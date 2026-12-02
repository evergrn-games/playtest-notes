@tool
extends EditorPlugin
## Playtest Notes: adds the PlaytestNotes autoload, its settings and its key, and packs the
## offline speech plugin (Vosk) into Android exports.

const AUTOLOAD := "PlaytestNotes"
const ACTION := "playtest_notes_toggle"

var _export: AndroidExport


func _enable_plugin() -> void:
	add_autoload_singleton(AUTOLOAD, "res://addons/playtest_notes/playtest_notes.gd")
	var key := "input/" + ACTION
	if not ProjectSettings.has_setting(key):
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_F9
		ProjectSettings.set_setting(key, {"deadzone": 0.5, "events": [ev]})
	ProjectSettings.save()


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD)


func _enter_tree() -> void:
	_add_settings()
	_export = AndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


func _add_settings() -> void:
	var defaults := preload("res://addons/playtest_notes/playtest_notes.gd").DEFAULTS
	for name in defaults:
		var key := "playtest_notes/" + str(name)
		if not ProjectSettings.has_setting(key):
			ProjectSettings.set_setting(key, defaults[name])
		ProjectSettings.set_initial_value(key, defaults[name])
		ProjectSettings.set_as_basic(key, true)


class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "PlaytestNotes"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	## Speech only goes into builds where notes can be taken (see playtest_notes/in_release_builds).
	func _wanted(debug: bool) -> bool:
		return debug or bool(ProjectSettings.get_setting("playtest_notes/in_release_builds", false))

	func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _wanted(debug):
			return PackedStringArray()
		return PackedStringArray(["playtest_notes/bin/playtest_notes_speech-release.aar"])

	func _get_android_dependencies(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _wanted(debug):
			return PackedStringArray()
		return PackedStringArray(["com.alphacephei:vosk-android:0.3.47@aar", "net.java.dev.jna:jna:5.13.0@aar"])
