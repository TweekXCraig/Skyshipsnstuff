extends MeshInstance3D

# Each row is a longitudinal station. Each entry is a starboard vertex at a deck boundary.
const HullGeometry = preload("res://hull_editor/hull_geometry.gd")
const MAX_BAYS := 6
const MAX_TIERS := 4
const WIDTH := 4.0
const HEIGHT := 6.5
const LENGTH := 10.0
const GAP := 0.35
const STEP := 1.25
const EDGE_THICKNESS := 0.025
const MATERIALIZED_SCALE := 2.0
const MATERIALIZED_BEAM_THICKNESS := 0.12
const POINT_THICKNESS := 0.075
const ADD_THICKNESS := 0.09
const HORIZONTAL_FACE_TOLERANCE := 5.0
const GRID_COLOR := Color(0.15, 0.95, 1.0)
const POINT_COLOR := Color(0.85, 1.0, 1.0)
const ADD_COLOR := Color(1.0, 0.63, 0.2)
const SELECTED_COLOR := Color(1.0, 0.91, 0.42)
const GIZMO_LENGTH := 1.25
const GIZMO_AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const GIZMO_COLORS := [Color(1.0, 0.28, 0.36), Color(0.55, 0.95, 0.25), Color(0.34, 0.65, 1.0)]

var stations: Array = []
var history: Array = []
var snapshot: Array = []
var handles: Array[Dictionary] = []
var axis := Vector3.RIGHT
var selected: Dictionary = {}
var grabbed: Dictionary = {}
var drag_start := Vector2.ZERO
var initial := Vector3.ZERO
var drag_snapshot: Array = []
var yaw := 0.8
var elevation := 0.38
var distance := 15.0
var message := ""
var camera: Camera3D
var ink := StandardMaterial3D.new()
var face_tint := StandardMaterial3D.new()


func _ready() -> void:
	for index in range(3):
		var section: Vector2 = HullGeometry.DEFAULT_SECTIONS[index]
		var z: float = HullGeometry.SECTION_Z[index]
		stations.append([Vector3(section.x * 0.65, 0, z), Vector3(section.x, section.y, z)])
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo = true
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	face_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	face_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	face_tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	face_tint.albedo_color = Color(0.15, 1.0, 0.34, 0.22)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


func open(view: Camera3D) -> void:
	camera = view
	snapshot = stations.duplicate(true)
	history.clear()
	message = ""
	show()
	_redraw()
	_update_camera()


func close(keep: bool) -> void:
	if not keep:
		stations = snapshot.duplicate(true)
	grabbed.clear()
	selected.clear()
	hide()


func _update_camera() -> void:
	var focus := global_position + Vector3.UP * 1.5
	var direction := Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	camera.global_position = focus + direction * distance
	camera.look_at(focus)


func status() -> String:
	return "%d/%d bays    %d/%d tiers    %s" % [
		stations.size() - 1, MAX_BAYS, stations[0].size() - 1, MAX_TIERS, message]


# Draw solid beams so thickness is visible from any orbit angle.
func _line(mesh_builder: ImmediateMesh, a: Vector3, b: Vector3, color: Color, thickness := EDGE_THICKNESS) -> void:
	var direction := (b - a).normalized()
	var reference := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var across := direction.cross(reference).normalized() * thickness * 0.5
	var up := direction.cross(across)
	var corners := [across + up, across - up, -across - up, -across + up]
	mesh_builder.surface_set_color(color)
	for i in range(corners.size()):
		var offset: Vector3 = corners[i]
		var next: Vector3 = corners[(i + 1) % corners.size()]
		for vertex in [a + offset, b + offset, b + next, a + offset, b + next, a + next]:
			mesh_builder.surface_add_vertex(vertex)
	for end in [a, b]:
		for i in [0, 1, 2, 0, 2, 3]:
			mesh_builder.surface_add_vertex(end + corners[i])


func _point(i: int, j: int, side: int) -> Vector3:
	var point: Vector3 = stations[i][j]
	point.x *= side
	return point


func _handle(lines: ImmediateMesh, pos: Vector3, data: Dictionary, color: Color) -> void:
	data.pos = pos
	handles.append(data)
	var is_point: bool = data.kind == "point"
	var thickness := POINT_THICKNESS if is_point else ADD_THICKNESS
	var half_size := 0.12 if is_point else 0.17
	for dir in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(lines, pos - dir * half_size, pos + dir * half_size, color, thickness)


func _redraw() -> void:
	handles.clear()
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ink)
	if message.begins_with("Yard boundary") or message == "Outside yard boundary":
		var corner := Vector3(-WIDTH, 0, -LENGTH)
		for x in [0.0, 2.0 * WIDTH]:
			for z in [0.0, 2.0 * LENGTH]:
				var base := corner + Vector3(x, 0, z)
				_line(lines, base, base + Vector3.UP * HEIGHT, ADD_COLOR)
				for y in [0.0, HEIGHT]:
					var edge: Vector3 = base + Vector3.UP * y
					if x == 0:
						_line(lines, edge, edge + Vector3.RIGHT * 2.0 * WIDTH, ADD_COLOR)
					if z == 0:
						_line(lines, edge, edge + Vector3.BACK * 2.0 * LENGTH, ADD_COLOR)
	_draw_frame(lines, EDGE_THICKNESS, true)
	for i in [0, stations.size()-1]:
		var direction := -1 if i == 0 else 1
		var end := _point(i, 0, 1)
		end.x = 0
		_handle(lines, end + Vector3.BACK * direction * 0.5, {"kind":"bay","front":i == 0}, ADD_COLOR)
	var top := _point(stations.size()/2, stations[0].size()-1, 1)
	top.x = 0
	_handle(lines, top + Vector3.UP * 0.5, {"kind":"tier"}, ADD_COLOR)
	if not selected.is_empty():
		_draw_gizmo(lines)
	lines.surface_end()
	_draw_deck_surface(lines, face_tint)
	mesh = lines


# Preview and construction share the same deck triangles and angle cutoff.
func _draw_deck_surface(target: ImmediateMesh, material: Material, frame_scale := 1.0) -> void:
	var vertices := PackedVector3Array()
	for station in range(stations.size() - 1):
		for level in range(stations[station].size()):
			_append_horizontal_face(vertices, _point(station, level, -1),
				_point(station, level, 1), _point(station + 1, level, 1),
				_point(station + 1, level, -1))

	if vertices.is_empty():
		return
	target.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for index in range(0, vertices.size(), 3):
		var a := vertices[index]
		var b := vertices[index + 1]
		var c := vertices[index + 2]
		target.surface_set_normal((c - a).cross(b - a).normalized())
		target.surface_add_vertex(a * frame_scale)
		target.surface_add_vertex(b * frame_scale)
		target.surface_add_vertex(c * frame_scale)
	target.surface_end()


func _append_horizontal_face(vertices: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# A horizontal plane has a vertical normal. Check both triangles on a warped face.
	var tolerance := cos(deg_to_rad(HORIZONTAL_FACE_TOLERANCE))
	var first := (b - a).cross(c - a).normalized()
	var second := (c - a).cross(d - a).normalized()
	if first.is_zero_approx() or second.is_zero_approx():
		return
	if absf(first.y) >= tolerance and absf(second.y) >= tolerance:
		vertices.append_array([a, b, c, a, c, d])


func _draw_frame(lines: ImmediateMesh, thickness: float, show_handles: bool, frame_scale := 1.0) -> void:
	for i in range(stations.size()):
		for j in range(stations[i].size()):
			_line(lines, _point(i,j,-1) * frame_scale, _point(i,j,1) * frame_scale, GRID_COLOR, thickness)
			for side in [-1, 1]:
				var pos := _point(i, j, side) * frame_scale
				if i > 0:
					_line(lines, pos, _point(i-1,j,side) * frame_scale, GRID_COLOR, thickness)
				if j > 0:
					_line(lines, pos, _point(i,j-1,side) * frame_scale, GRID_COLOR, thickness)
				if not show_handles:
					continue
				var active: bool = not selected.is_empty() and selected.i == i and selected.j == j and selected.side == side
				_handle(lines, pos, {"kind":"point", "i":i, "j":j, "side":side}, SELECTED_COLOR if active else POINT_COLOR)


func build_physical_frame() -> StaticBody3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(0.55, 0.36, 0.2)
	surface.roughness = 0.8
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beams := ImmediateMesh.new()
	beams.surface_begin(Mesh.PRIMITIVE_TRIANGLES, surface)
	_draw_frame(beams, MATERIALIZED_BEAM_THICKNESS, false, MATERIALIZED_SCALE)
	beams.surface_end()

	var decking := StandardMaterial3D.new()
	decking.albedo_color = Color(0.66, 0.48, 0.29)
	decking.roughness = 0.85
	decking.cull_mode = BaseMaterial3D.CULL_DISABLED
	_draw_deck_surface(beams, decking, MATERIALIZED_SCALE)

	var frame := StaticBody3D.new()
	frame.name = "MaterializedFrame"
	var visual := MeshInstance3D.new()
	visual.mesh = beams
	frame.add_child(visual)
	var collider := CollisionShape3D.new()
	var shape := beams.create_trimesh_shape()
	shape.backface_collision = true
	collider.shape = shape
	frame.add_child(collider)
	return frame


func resize_frame(tier: bool, front: bool, add: bool) -> void:
	var count: int = stations[0].size()-1 if tier else stations.size()-1
	var limit := MAX_TIERS if tier else MAX_BAYS
	if (add and count >= limit) or (not add and count <= 1):
		message = "Tier limit reached" if tier else "Bay limit reached"
		return
	var before := stations.duplicate(true)
	if tier:
		for row in stations:
			if add:
				row.append(row.back() + Vector3.UP * STEP)
			else:
				row.pop_back()
	elif add:
		var row: Array = (stations.front() if front else stations.back()).duplicate()
		for j in range(row.size()):
			row[j].z += -STEP if front else STEP
		stations.insert(0 if front else stations.size(), row)
	else:
		stations.remove_at(0 if front else stations.size()-1)
	if not _valid():
		stations = before
		message = "Outside yard boundary"
		_redraw()
		return
	history.append(before)
	message = ""
	_redraw()


func _valid() -> bool:
	for i in range(stations.size()):
		for j in range(stations[i].size()):
			var p: Vector3 = stations[i][j]
			if p.x < GAP or p.x > WIDTH or p.y < 0 or p.y > HEIGHT or absf(p.z) > LENGTH:
				return false
			# Separate adjacent rows and levels even when control points are skewed.
			if i > 0:
				for previous in stations[i-1]:
					if p.z - previous.z < GAP:
						return false
			if j > 0:
				for row in stations:
					if p.y - row[j-1].y < GAP:
						return false
	return true


func _pick(mouse: Vector2) -> Dictionary:
	var nearest := 15.0
	var result := {}
	var best_depth := INF
	for handle in handles:
		var world := to_global(handle.pos)
		if camera.is_position_behind(world):
			continue
		var pixels := camera.unproject_position(world).distance_to(mouse)
		var depth := camera.global_position.distance_to(world)
		if pixels < nearest or (is_equal_approx(pixels, nearest) and depth < best_depth):
			nearest = pixels
			best_depth = depth
			result = handle
	return result


func _draw_gizmo(mesh_builder: ImmediateMesh) -> void:
	var origin := _point(selected.i, selected.j, selected.side)
	for i in range(GIZMO_AXES.size()):
		var direction: Vector3 = GIZMO_AXES[i]
		var color: Color = GIZMO_COLORS[i]
		var tip := origin + direction * GIZMO_LENGTH
		var base := tip - direction * 0.24
		_line(mesh_builder, origin, base, color, 0.04)
		var reference := Vector3.RIGHT if direction == Vector3.UP else Vector3.UP
		var across := direction.cross(reference) * 0.115
		var up := direction.cross(across)
		var corners := [base + across + up, base + across - up, base - across - up, base - across + up]
		mesh_builder.surface_set_color(color)
		for j in range(corners.size()):
			mesh_builder.surface_add_vertex(tip)
			mesh_builder.surface_add_vertex(corners[j])
			mesh_builder.surface_add_vertex(corners[(j + 1) % corners.size()])


func _pick_axis(mouse: Vector2) -> Vector3:
	if selected.is_empty():
		return Vector3.ZERO
	var origin := _point(selected.i, selected.j, selected.side)
	var start := camera.unproject_position(to_global(origin))
	if start.distance_to(mouse) < 12.0:
		return Vector3.ZERO
	var nearest := 12.0
	var result := Vector3.ZERO
	for direction: Vector3 in GIZMO_AXES:
		var end := camera.unproject_position(to_global(origin + direction * GIZMO_LENGTH))
		if start.distance_squared_to(end) < 16.0:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(mouse, start, end)
		var pixels := closest.distance_to(mouse)
		if pixels < nearest:
			nearest = pixels
			result = direction
	return result


func _drag(mouse: Vector2) -> void:
	var world := to_global(initial)
	var direction := global_basis * axis
	var screen_axis := camera.unproject_position(world + direction) - camera.unproject_position(world)
	if screen_axis.length_squared() < 4.0:
		message = "Orbit to see this axis"
		return
	# Project the cursor displacement onto the chosen local axis.
	var offset := (mouse - drag_start).dot(screen_axis) / screen_axis.length_squared()
	var proposed := initial + axis * offset
	proposed.x *= int(grabbed.side)
	var previous: Vector3 = stations[grabbed.i][grabbed.j]
	stations[grabbed.i][grabbed.j] = proposed
	if not _valid():
		stations[grabbed.i][grabbed.j] = previous
		message = "Yard boundary or minimum spacing reached"
		_redraw()
		return
	message = ""
	_redraw()


func handle_event(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				axis = _pick_axis(event.position)
				if axis != Vector3.ZERO:
					grabbed = selected.duplicate()
					drag_start = event.position
					initial = _point(grabbed.i, grabbed.j, grabbed.side)
					drag_snapshot = stations.duplicate(true)
					return
				var handle := _pick(event.position)
				selected = handle.duplicate() if handle.get("kind") == "point" else {}
				if not handle.is_empty() and selected.is_empty():
					resize_frame(handle.kind == "tier", handle.get("front", false), not event.shift_pressed)
				_redraw()
			else:
				if not grabbed.is_empty() and stations != drag_snapshot:
					history.append(drag_snapshot)
				grabbed = {}
		elif grabbed.is_empty() and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance + (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0), 6.0, 34.0)
			_update_camera()
	elif event is InputEventMouseMotion:
		if not grabbed.is_empty():
			_drag(event.position)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= event.relative.x * 0.01
			elevation = clampf(elevation + event.relative.y * 0.008, -0.25, 1.35)
			_update_camera()
	elif event is InputEventKey and event.pressed and not event.echo and grabbed.is_empty():
		if event.ctrl_pressed and event.physical_keycode == KEY_Z:
			if not history.is_empty():
				stations = history.pop_back()
				selected.clear()
				message = ""
				_redraw()
			return
