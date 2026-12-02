extends Node3D
## A room to try Playtest Notes in. WASD / arrows to walk, mouse to look (click to capture,
## Esc to free the mouse), F9 to take a note. Things in the "playtest_notes" group are named in
## each note when you're near them.

var _yaw := 0.0
var _pitch := 0.0
@onready var cam: Camera3D = $Camera3D


func _ready() -> void:
	PlaytestNotes.context = func() -> String: return "demo room"
	var colors := {"Red crate": Color(0.8, 0.2, 0.2), "Green crate": Color(0.2, 0.7, 0.3), "Blue pillar": Color(0.2, 0.4, 0.9)}
	var spots := [Vector3(-3, 0.5, -4), Vector3(3, 0.5, -6), Vector3(0, 1.5, -10)]
	var i := 0
	for title in colors:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new() if i < 2 else CylinderMesh.new()
		if i == 2:
			(m.mesh as CylinderMesh).height = 3.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colors[title]
		m.material_override = mat
		m.position = spots[i]
		m.set_meta("note_name", title)
		m.add_to_group("playtest_notes")
		add_child(m)
		i += 1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.003
		_pitch = clampf(_pitch - event.relative.y * 0.003, -1.4, 1.4)
		cam.rotation = Vector3(_pitch, _yaw, 0)


func _process(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.z -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.z += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	var move := Basis(Vector3.UP, _yaw) * dir.normalized() * 4.0 * delta
	cam.position += Vector3(move.x, 0, move.z)
