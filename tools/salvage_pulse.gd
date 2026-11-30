extends Node3D

const TRAVEL_DISTANCE := 4.0
const TRAVEL_TIME := 0.18
const BREAKUP_TIME := 0.20

var spark_mesh := BoxMesh.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ff342b")
	spark_mesh.material = material


func fire(origin: Vector3, direction: Vector3, collision_mask: int) -> void:
	# Resolve the visual impact once so the tween stops at the hit or the range limit.
	var endpoint := origin + direction * TRAVEL_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint, collision_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var normal := Vector3.ZERO
	if not hit.is_empty():
		endpoint = hit.position
		normal = hit.normal
	var pulse := Node3D.new()
	add_child(pulse)
	pulse.top_level = true
	var up := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	pulse.global_transform = Transform3D(Basis.looking_at(direction, up), origin)
	var streak := _make_mesh(pulse, Vector3(0.055, 0.055, 0.45))
	streak.position.z = 0.225
	var flight := pulse.create_tween()
	flight.tween_property(pulse, "position", endpoint, TRAVEL_TIME * origin.distance_to(endpoint) / TRAVEL_DISTANCE)
	flight.tween_callback(_break_apart.bind(pulse, streak, normal))


func _break_apart(pulse: Node3D, streak: MeshInstance3D, normal: Vector3) -> void:
	streak.hide()
	var impact := not normal.is_zero_approx()
	if impact:
		var up := Vector3.RIGHT if absf(normal.dot(Vector3.UP)) > 0.99 else Vector3.UP
		pulse.global_basis = Basis.looking_at(normal, up)
	var burst := pulse.create_tween().set_parallel(true)
	var spark_count := 12 if impact else 7
	for index in spark_count:
		var angle := TAU * index / spark_count
		var spark := _make_mesh(pulse, Vector3(0.045, 0.045, 0.09))
		spark.rotation.z = angle
		var destination := Vector3(cos(angle), sin(angle), -0.5) * (0.48 if impact else 0.27)
		burst.tween_property(spark, "position", destination, BREAKUP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		burst.tween_property(spark, "scale", Vector3.ZERO, BREAKUP_TIME)
	burst.chain().tween_callback(pulse.queue_free)


func _make_mesh(parent: Node3D, dimensions: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = spark_mesh
	instance.scale = dimensions
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
