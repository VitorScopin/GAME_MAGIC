class_name Tornado
extends Node3D
## Vento + Vento: um tornado que anda devagar, puxa e levanta objetos (e você).

var life := 7.0
var radius := 7.0
var drift := Vector3.ZERO


func _ready() -> void:
	drift = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 1.5
	var p := CPUParticles3D.new()
	p.amount = 160
	p.lifetime = 1.6
	p.mesh = QuadMesh.new()
	(p.mesh as QuadMesh).size = Vector2(0.6, 0.6)
	(p.mesh as QuadMesh).material = Fx.particle_material(false)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.2
	p.emission_ring_inner_radius = 0.6
	p.emission_ring_height = 0.5
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3.ZERO
	p.tangential_accel_min = 25.0
	p.tangential_accel_max = 35.0
	p.radial_accel_min = 2.0
	p.radial_accel_max = 4.0
	p.color_ramp = Fx.ramp(Color(0.85, 0.9, 0.95, 0.7), Color(0.85, 0.9, 0.95, 0.0))
	add_child(p)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	global_position += drift * delta
	for n in Magic.nodes_in_radius(get_tree(), global_position, radius + 4.0):
		var rb := n as RigidBody3D
		if rb == null or rb.freeze:
			continue
		var to_axis := global_position - rb.global_position
		to_axis.y = 0.0
		var dist := to_axis.length()
		if dist > radius:
			continue
		var tangent := to_axis.normalized().cross(Vector3.UP)
		var height := rb.global_position.y - global_position.y
		var lift := 22.0 if height < 10.0 else 4.0
		var f := to_axis.normalized() * 14.0 + tangent * 18.0 + Vector3.UP * lift
		rb.apply_central_force(f * rb.mass * (1.0 - dist / (radius + 1.0)) * clampf(10.0 / rb.mass, 0.25, 1.0) * 2.0)
	for pl in get_tree().get_nodes_in_group("player"):
		var d := (pl as Node3D).global_position - global_position
		d.y = 0.0
		if d.length() < radius * 0.6 and pl.has_method("knockback"):
			pl.knockback(Vector3.UP * 30.0 * delta + d.normalized().cross(Vector3.UP) * 10.0 * delta)
