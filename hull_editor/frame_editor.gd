extends MeshInstance3D
## Holographic, mirrored frame editor for the shipyard.
##
## DATA MODEL
##   stations[i][j] is the STARBOARD vertex (x > 0) at length station i, height level j.
##   The port vertex is never stored: _point() flips the sign of x when drawing, so every
##   edit is automatically mirrored and the frame can never become asymmetric.
##   Bays   = gaps between consecutive stations  (stations.size() - 1)
##   Tiers  = gaps between consecutive levels    (stations[0].size() - 1)
##
## LIFECYCLE (driven by flight_test.gd)
##   open(camera)  -> snapshot the draft, show the hologram, take over the editor camera.
##   handle_event  -> forwarded input: select, drag arrows, add/remove bays, undo, orbit.
##   close(keep)   -> keep the draft (Enter) or restore the snapshot (Esc).
##   build_physical_frame() -> turn the current draft into a collidable rigid body.
##
## RENDERING
##   The whole hologram is rebuilt into one ImmediateMesh by _redraw() after every edit.
##   _redraw() also rebuilds `handles`, the list of clickable points that _pick() searches.

const SKYSHIP_SCENE := preload("res://skyship/skyship.tscn")
const START_STATIONS_Z := [-3.6, 0.0, 3.25]
const START_SECTIONS := [Vector2(0.75, 0.65), Vector2(1.35, 1.25), Vector2(1.2, 1.1)]

# --- Size limits (metres, local space, origin on the pedestal top) ---
const MAX_BAYS := 6        # length-wise sections
const MAX_TIERS := 4       # vertical sections
const WIDTH := 4.0         # yard half-width: max |x| of any vertex
const HEIGHT := 6.5        # yard height: max y
const LENGTH := 10.0       # yard half-length: max |z|
const GAP := 0.35          # min |x| of a vertex and min spacing between neighbouring stations/levels
const STEP := 1.25         # distance a new bay or tier is extruded

# --- Visual sizes ---
const EDGE_THICKNESS := 0.025                # hologram beam cross-section
const MATERIALIZED_SCALE := 2.0              # real frame is the draft scaled by this
const MATERIALIZED_BEAM_THICKNESS := 0.12
const BEAM_DENSITY := 200.0 # kg/m³ for lightweight structural timber
const DECK_MASS_PER_AREA := 3.0 # kg/m² for lightweight decking
const BEAM_VERTEX_COUNT := 36 # Four side quads and two end caps.    # real frame beam cross-section
const POINT_THICKNESS := 0.075               # vertex grip cross-section
const ADD_THICKNESS := 0.09                  # orange add-handle cross-section
const HORIZONTAL_FACE_TOLERANCE := 5.0       # degrees from level at which a face becomes a deck

# --- Colors ---
const GRID_COLOR := Color(0.15, 0.95, 1.0)
const POINT_COLOR := Color(0.85, 1.0, 1.0)
const ADD_COLOR := Color(1.0, 0.63, 0.2)
const SELECTED_COLOR := Color(1.0, 0.91, 0.42)

# --- Translation gizmo: one arrow per local axis (red = width, green = height, blue = length) ---
const GIZMO_LENGTH := 1.25
const GIZMO_AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const GIZMO_COLORS := [Color(1.0, 0.28, 0.36), Color(0.55, 0.95, 0.25), Color(0.34, 0.65, 1.0)]

# The editable draft. Array of stations, each an Array[Vector3] of starboard vertices.
var stations: Array = []
# Undo stack: each entry is a deep copy of `stations` from before one edit or drag.
var history: Array = []
# Copy of `stations` taken in open(); restored when the session is cancelled.
var snapshot: Array = []
# Clickable targets, rebuilt by _redraw(). Each is a Dictionary:
#   {kind: "point", i, j, side, pos}  - a vertex grip
#   {kind: "bay", front: bool, pos}   - orange end handle (add/remove a bay)
#   {kind: "tier", pos}               - orange top handle (add/remove a tier)
var handles: Array[Dictionary] = []
# Local axis currently being dragged (one of GIZMO_AXES).
var axis := Vector3.RIGHT
# Vertex handle that currently shows the gizmo; empty when nothing is selected.
var selected: Dictionary = {}
# Copy of `selected` while an arrow drag is in progress; empty otherwise.
var grabbed: Dictionary = {}
# Drag state: cursor position and vertex position (local, port-mirrored) at the press.
var drag_start := Vector2.ZERO
var initial := Vector3.ZERO
# `stations` as it was at the press, pushed to `history` on release if the drag changed anything.
var drag_snapshot: Array = []
# Orbit camera: angle around the frame, angle above the horizon, and distance from the focus.
var yaw := 0.8
var elevation := 0.38
var distance := 15.0
# Status text shown in the HUD. A "Yard boundary..." message also draws the yard box.
var message := ""
var camera: Camera3D
# Unshaded vertex-colored material for beams, handles and gizmo.
var ink := StandardMaterial3D.new()
# Translucent green material for deck candidate faces.
var face_tint := StandardMaterial3D.new()


func _ready() -> void:
	# Starting frame: three stations (two bays), one tier. Each station stores the keel
	# vertex at y = 0 and the deck vertex at the section's depth, using the hull prototype's sizes.
	for index in range(START_SECTIONS.size()):
		var section: Vector2 = START_SECTIONS[index]
		var z: float = START_STATIONS_Z[index]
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


## Start an editing session using `view` as the orbit camera.
func open(view: Camera3D) -> void:
	camera = view
	snapshot = stations.duplicate(true)
	history.clear()
	message = ""
	show()
	_redraw()
	_update_camera()


## End the session. keep = true commits the draft; false restores the entry snapshot.
func close(keep: bool) -> void:
	if not keep:
		stations = snapshot.duplicate(true)
	grabbed.clear()
	selected.clear()
	hide()


# Place the camera on a sphere around the frame (yaw/elevation/distance) and look at it.
func _update_camera() -> void:
	var focus := global_position + Vector3.UP * 1.5
	var direction := Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	camera.global_position = focus + direction * distance
	camera.look_at(focus)


# HUD readout: current/max bays and tiers plus the latest warning.
func status() -> String:
	return "%d/%d bays    %d/%d tiers    %s" % [
		stations.size() - 1, MAX_BAYS, stations[0].size() - 1, MAX_TIERS, message]


# Draw solid beams so thickness is visible from any orbit angle.
# Emits a square-section prism from a to b (4 side quads + 2 end caps) as triangles.
# `across` and `up` are two perpendicular vectors that span the cross-section. The reference
# axis switches when the beam is nearly vertical so the cross product never degenerates.
# Note: a zero-length segment would normalize to NaN, so callers must not pass a == b.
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


# Local position of a vertex. side = +1 is starboard (as stored), -1 is the mirrored port copy.
func _point(i: int, j: int, side: int) -> Vector3:
	var point: Vector3 = stations[i][j]
	point.x *= side
	return point


# Register a clickable handle (stored in `handles` for picking) and draw it as a 3-axis cross.
# `data` must contain "kind"; its "pos" is filled in here.
func _handle(lines: ImmediateMesh, pos: Vector3, data: Dictionary, color: Color) -> void:
	data.pos = pos
	handles.append(data)
	var is_point: bool = data.kind == "point"
	var thickness := POINT_THICKNESS if is_point else ADD_THICKNESS
	var half_size := 0.12 if is_point else 0.17
	for dir in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_line(lines, pos - dir * half_size, pos + dir * half_size, color, thickness)


# Rebuild the entire hologram and the handle list. Called after every state change.
# Surface 0 (ink): yard box (only after a boundary warning), frame beams, vertex grips,
# add handles and the gizmo. Surface 1 (face_tint): translucent deck faces.
func _redraw() -> void:
	handles.clear()
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES, ink)
	# Flash the yard envelope as an orange box right after a rejected edit.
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
	# Bay handles sit 0.5 m beyond the centre of the first and last station (front = bow).
	for i in [0, stations.size()-1]:
		var direction := -1 if i == 0 else 1
		var end := _point(i, 0, 1)
		end.x = 0
		_handle(lines, end + Vector3.BACK * direction * 0.5, {"kind":"bay","front":i == 0}, ADD_COLOR)
	# Tier handle floats 0.5 m above the centreline of the top level at the middle station.
	var top := _point(stations.size()/2, stations[0].size()-1, 1)
	top.x = 0
	_handle(lines, top + Vector3.UP * 0.5, {"kind":"tier"}, ADD_COLOR)
	if not selected.is_empty():
		_draw_gizmo(lines)
	lines.surface_end()
	_draw_deck_surface(lines, face_tint)
	mesh = lines


# Preview and construction share the same deck triangles and angle cutoff.
# Every quad between two neighbouring stations on one level is a deck candidate.
# `frame_scale` lets build_physical_frame() reuse this at 2x size.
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


# Draw the wireframe: a cross beam per (station, level) from port to starboard, plus
# longitudinal and vertical beams on each side. With show_handles it also registers a
# grip per vertex (gold when selected). Used for both the hologram and the real frame.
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


## Validate a saved draft before replacing the current layout.
func restore_draft(layout: Array) -> bool:
	if layout.size() < 2 or layout.size() > MAX_BAYS + 1:
		return false
	if not layout[0] is Array or layout[0].size() < 2 or layout[0].size() > MAX_TIERS + 1:
		return false
	for row in layout:
		if not row is Array or row.size() != layout[0].size():
			return false
		for point in row:
			if not point is Vector3 or not point.is_finite():
				return false
	var previous := stations
	stations = layout.duplicate(true)
	if not _valid():
		stations = previous
		return false
	return true


## Build the solid frame at 2x scale. The caller adds it to the scene.
func build_physical_frame() -> RigidBody3D:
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

	# Attach the generated hull to the flight controller.
	var frame = SKYSHIP_SCENE.instantiate()
	frame.name = "MaterializedFrame"
	frame.freeze = true

	var visual := MeshInstance3D.new()
	visual.mesh = beams
	frame.add_child(visual)
	var bounds := beams.get_aabb()
	frame.engine_reference_half_width = bounds.size.x * 0.5
	var frame_mass := 0.0
	var mass_moment := Vector3.ZERO

	# Moving bodies need convex shapes. Keep the spaces between beams and decks open.
	var beam_vertices: PackedVector3Array = beams.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for index in range(0, beam_vertices.size(), BEAM_VERTEX_COUNT):
		# Opposite corners give the center of each end of the rendered beam.
		var a := (beam_vertices[index] + beam_vertices[index + 12]) * 0.5
		var b := (beam_vertices[index + 1] + beam_vertices[index + 13]) * 0.5
		var direction := (b - a).normalized()
		var up := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var box := BoxShape3D.new()
		box.size = Vector3(MATERIALIZED_BEAM_THICKNESS, MATERIALIZED_BEAM_THICKNESS, a.distance_to(b))
		var beam_mass := box.size.x * box.size.y * box.size.z * BEAM_DENSITY
		frame_mass += beam_mass
		mass_moment += (a + b) * 0.5 * beam_mass
		var collider := CollisionShape3D.new()
		collider.shape = box
		collider.transform = Transform3D(Basis.looking_at(direction, up), (a + b) * 0.5)
		frame.add_child(collider)
		if (index + BEAM_VERTEX_COUNT) % (BEAM_VERTEX_COUNT * 32) == 0:
			await get_tree().process_frame
	if beams.get_surface_count() > 1:
		var decks: PackedVector3Array = beams.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		for index in range(0, decks.size(), 3):
			var a := decks[index]
			var b := decks[index + 1]
			var c := decks[index + 2]
			var deck_mass := (b - a).cross(c - a).length() * 0.5 * DECK_MASS_PER_AREA
			frame_mass += deck_mass
			mass_moment += (a + b + c) / 3.0 * deck_mass
		for index in range(0, decks.size(), 6):
			var triangle := decks.slice(index, index + 3)
			var fourth := decks[index + 5]
			var plane := Plane(triangle[0], triangle[1], triangle[2])
			if absf(plane.distance_to(fourth)) < 0.001:
				triangle.append(fourth)
				_add_deck_collider(frame, triangle)
			else:
				_add_deck_collider(frame, triangle)
				_add_deck_collider(frame, decks.slice(index + 3, index + 6))
			if (index + 6) % 48 == 0:
				await get_tree().process_frame
	_add_exterior_envelope(frame)
	frame.frame_mass = frame_mass
	frame.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	frame.center_of_mass = mass_moment / frame_mass
	return frame


func _add_exterior_envelope(frame: RigidBody3D) -> void:
	# The convex wrap bridges frame openings and is queried only by exterior mounts.
	var points := PackedVector3Array()
	for station in range(stations.size()):
		for level in range(stations[station].size()):
			for side in [-1, 1]:
				points.append(_point(station, level, side) * MATERIALIZED_SCALE)
	var envelope := Area3D.new()
	envelope.collision_layer = PlaceablePart.EXTERIOR_LAYER
	envelope.collision_mask = 0
	envelope.monitoring = false
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collider := CollisionShape3D.new()
	collider.shape = shape
	envelope.add_child(collider)
	frame.add_child(envelope)


func _add_deck_collider(frame: RigidBody3D, surface: PackedVector3Array) -> void:
	var points := surface.duplicate()
	for vertex in surface:
		points.append(vertex + Vector3.DOWN * 0.05)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.set_meta("deck_surface", true)
	frame.add_child(collider)


## Add or remove one outer bay (tier = false) or the top tier (tier = true).
## `front` picks which end of the frame for bays. Adds duplicate the outermost station or
## level and offset it by STEP. A change that fails _valid() is rolled back; a successful
## one is pushed on the undo stack.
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


# True when every vertex is inside the yard envelope and neighbours keep their spacing.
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


# Find the handle nearest the cursor in screen space (within 15 px). Ties go to the one
# closer to the camera. Returns {} if nothing is close enough.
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


# Draw the three arrows (shaft + four-sided cone tip) at the selected vertex.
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


# Which gizmo arrow, if any, is under the cursor? Compares the cursor with each arrow's
# projected 2D segment (within 12 px). Returns Vector3.ZERO for none. Ignores clicks right
# on the vertex and arrows that point almost straight at the camera (under 4 px long).
#
# Returns {"axis": Vector3, "pixels": float}; pixels is the cursor's distance to the arrow,
# so the caller can compare it with the distance to a handle (see handle_event).
func _pick_axis(mouse: Vector2) -> Dictionary:
	var result := {"axis": Vector3.ZERO, "pixels": INF}
	if selected.is_empty():
		return result
	var origin := _point(selected.i, selected.j, selected.side)
	var start := camera.unproject_position(to_global(origin))
	if start.distance_to(mouse) < 12.0:
		return result
	var nearest := 12.0
	for direction: Vector3 in GIZMO_AXES:
		var end := camera.unproject_position(to_global(origin + direction * GIZMO_LENGTH))
		if start.distance_squared_to(end) < 16.0:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(mouse, start, end)
		var pixels := closest.distance_to(mouse)
		if pixels < nearest:
			nearest = pixels
			result = {"axis": direction, "pixels": pixels}
	return result


# Move the grabbed vertex along `axis` following the cursor.
# 1. Project one unit of the axis onto the screen to get its on-screen direction.
# 2. Dot the cursor travel since the press with that direction -> distance in local units.
# 3. Apply it to the vertex's position at the press (`initial`), not the current one, so the
#    result depends only on where the cursor is and does not accumulate error.
# If the new shape is invalid, the vertex is clamped to the farthest valid offset: every rule
# in _valid() is a linear limit on this one vertex, so the valid offsets form an interval that
# contains 0 (the position at the press). A bisection between 0 and the requested offset finds its edge.
func _drag(mouse: Vector2) -> void:
	var world := to_global(initial)
	var direction := global_basis * axis
	var screen_axis := camera.unproject_position(world + direction) - camera.unproject_position(world)
	if screen_axis.length_squared() < 4.0:
		message = "Orbit to see this axis"
		return
	# Project the cursor displacement onto the chosen local axis.
	var offset := (mouse - drag_start).dot(screen_axis) / screen_axis.length_squared()
	var previous: Vector3 = stations[grabbed.i][grabbed.j]
	var previous_message := message
	if _place_dragged(offset):
		message = ""
	else:
		var valid_offset := 0.0
		var invalid_offset := offset
		for _step in range(14):
			var middle := (valid_offset + invalid_offset) * 0.5
			if _place_dragged(middle):
				valid_offset = middle
			else:
				invalid_offset = middle
		# Settle on the last valid offset; fall back to the old position if even that fails.
		if not _place_dragged(valid_offset):
			stations[grabbed.i][grabbed.j] = previous
		message = "Yard boundary or minimum spacing reached"
	# A drag held against a limit can resolve to the same visible state repeatedly.
	if stations[grabbed.i][grabbed.j] != previous or message != previous_message:
		_redraw()


# Put the grabbed vertex at `offset` along `axis` from where the drag began; true if the
# frame is still valid. The vertex is left at that position either way.
func _place_dragged(offset: float) -> bool:
	var proposed := initial + axis * offset
	# `initial` came from _point(), which is mirrored for the port side; flip back to the
	# stored starboard coordinate.
	proposed.x *= int(grabbed.side)
	stations[grabbed.i][grabbed.j] = proposed
	return _valid()


# Finish the current arrow drag, recording one undo step if it changed the frame.
func _end_drag() -> void:
	if not grabbed.is_empty() and stations != drag_snapshot:
		history.append(drag_snapshot)
	grabbed = {}


# A mouse release can be lost when the window loses focus mid-drag; end the drag then.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_drag()


## Entry point for input while the editor is open (called by flight_test.gd).
## Left press: an arrow nearer the cursor than any handle starts a drag; otherwise pick a handle -
## a vertex becomes selected, an orange handle adds a bay/tier (Shift removes), empty space deselects.
## Left release: commit the drag to the undo stack if it changed anything.
## Motion: drag, or orbit while the right button is held. Wheel: zoom. Ctrl+Z: undo.
func handle_event(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var handle := _pick(event.position)
				# An arrow starts a drag only if it is nearer the cursor than any handle, so
				# a vertex or orange handle lying on an arrow can still be clicked.
				var arrow := _pick_axis(event.position)
				var handle_pixels := INF
				if not handle.is_empty():
					handle_pixels = camera.unproject_position(to_global(handle.pos)).distance_to(event.position)
				if arrow.axis != Vector3.ZERO and arrow.pixels < handle_pixels:
					axis = arrow.axis
					grabbed = selected.duplicate()
					drag_start = event.position
					initial = _point(grabbed.i, grabbed.j, grabbed.side)
					drag_snapshot = stations.duplicate(true)
					return
				# Only vertex grips stay selected; add handles act immediately.
				selected = handle.duplicate() if handle.get("kind") == "point" else {}
				if not handle.is_empty() and selected.is_empty():
					resize_frame(handle.kind == "tier", handle.get("front", false), not event.shift_pressed)
				_redraw()
			else:
				_end_drag()
		elif grabbed.is_empty() and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			distance = clampf(distance + (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0), 6.0, 34.0)
			_update_camera()
	elif event is InputEventMouseMotion:
		if not grabbed.is_empty() and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			# The release was missed (e.g. alt-tab); treat this motion as the release.
			_end_drag()
		elif not grabbed.is_empty():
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
