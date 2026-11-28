extends RefCounted

const SECTION_Z := [-3.6, 0.0, 3.25]
const DECK_Y := 0.54
const DEFAULT_SECTIONS := [Vector2(0.75, 0.65), Vector2(1.35, 1.25), Vector2(1.2, 1.1)]


static func ring(index: int, section: Vector2) -> PackedVector3Array:
	var z: float = SECTION_Z[index]
	var keel_y := DECK_Y - section.y
	var keel_width := section.x * 0.65
	return PackedVector3Array([
		Vector3(-section.x, DECK_Y, z),
		Vector3(section.x, DECK_Y, z),
		Vector3(keel_width, keel_y, z),
		Vector3(-keel_width, keel_y, z),
	])


static func build_mesh(sections: Array[Vector2], material: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for index in range(sections.size() - 1):
		var front := ring(index, sections[index])
		var back := ring(index + 1, sections[index + 1])
		for side in range(front.size()):
			var next := (side + 1) % front.size()
			_triangle(surface, front[side], back[next], back[side])
			_triangle(surface, front[side], front[next], back[next])
	var bow := ring(0, sections[0])
	var stern := ring(sections.size() - 1, sections.back())
	_triangle(surface, bow[0], bow[2], bow[1])
	_triangle(surface, bow[0], bow[3], bow[2])
	_triangle(surface, stern[0], stern[1], stern[2])
	_triangle(surface, stern[0], stern[2], stern[3])
	surface.generate_normals()
	surface.set_material(material)
	return surface.commit()


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
