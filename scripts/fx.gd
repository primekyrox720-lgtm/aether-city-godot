class_name Fx
## Petits effets visuels bon marché (aucune lumière dynamique) : traçantes et éclats.

static func tracer(parent: Node, a: Vector3, b: Vector3, color: Color) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new(); box.size = Vector3(0.03, 0.03, len)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color * 2.0
	box.material = m
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
	# éclat au départ (flash) et à l'impact
	_spark(parent, a, Color(1.0, 0.8, 0.3), 0.18)
	_spark(parent, b, Color(1.0, 0.95, 0.7), 0.12)
	parent.get_tree().create_timer(0.06).timeout.connect(mi.queue_free)

static func _spark(parent: Node, p: Vector3, color: Color, r: float) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 8; s.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color * 2.5
	s.material = m
	mi.mesh = s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = p
	parent.get_tree().create_timer(0.05).timeout.connect(mi.queue_free)
