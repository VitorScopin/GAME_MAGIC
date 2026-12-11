class_name Fx
extends RefCounted
## Efeitos visuais simples feitos com CPUParticles3D (sem arquivos de arte).

static var _mats := {}


static func particle_material(emissive: bool = true) -> StandardMaterial3D:
	var key := "e" if emissive else "n"
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if emissive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mats[key] = m
	return m


static func _quad(size: float, emissive: bool = true) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = particle_material(emissive)
	return q


static func ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


## Explosão de partículas que se apaga sozinha.
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 40,
		speed: float = 6.0, life: float = 0.8, size: float = 0.35) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.mesh = _quad(size)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -3, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.color_ramp = ramp(color, Color(color.r, color.g, color.b, 0.0))
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	_free_later(p, life + 0.5)
	if color.v > 0.5:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 3.0
		light.omni_range = speed * 1.5
		parent.add_child(light)
		light.global_position = pos
		var tw := light.create_tween()
		tw.tween_property(light, "light_energy", 0.0, life)
		tw.tween_callback(light.queue_free)


## Jato de partículas em cone (rajadas, nevasca, tempestade de fogo).
static func cone_burst(parent: Node, pos: Vector3, dir: Vector3, color: Color,
		length: float = 12.0, angle: float = 30.0, amount: int = 80) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.8
	p.amount = amount
	p.lifetime = 0.7
	p.mesh = _quad(0.5)
	p.direction = Vector3.FORWARD
	p.spread = angle
	p.initial_velocity_min = length * 1.2
	p.initial_velocity_max = length * 1.8
	p.damping_min = length * 0.8
	p.damping_max = length * 1.2
	p.gravity = Vector3.ZERO
	p.color_ramp = ramp(color, Color(color.r, color.g, color.b, 0.0))
	parent.add_child(p)
	p.global_position = pos
	p.look_at(pos + dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	p.emitting = true
	_free_later(p, 1.5)


## Fogo contínuo para objetos em chamas.
static func fire_emitter(extents: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.9
	p.mesh = _quad(0.45)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, 2.5, 0)
	p.local_coords = false
	p.color_ramp = ramp(Color(1.0, 0.75, 0.2, 1.0), Color(0.9, 0.1, 0.0, 0.0))
	return p


static func _free_later(n: Node, t: float) -> void:
	var timer := n.get_tree().create_timer(t)
	timer.timeout.connect(func(): if is_instance_valid(n): n.queue_free())
