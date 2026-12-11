class_name SpellProjectile
extends Node3D
## Projétil mágico. Usa raycast a cada quadro para não atravessar objetos.

var kind := "fire"          # fire, meteor, ice, steam
var velocity := Vector3.ZERO
var gravity := 0.0
var life := 4.0
var exclude: Array[RID] = []
var color := Color(1, 0.5, 0.1)
var radius := 0.25


func _ready() -> void:
	match kind:
		"fire":
			color = Color(1.0, 0.45, 0.1)
		"meteor":
			color = Color(1.0, 0.3, 0.05)
			radius = 0.7
			gravity = 9.0
		"ice":
			color = Color(0.6, 0.9, 1.0)
			radius = 0.2
		"steam":
			color = Color(0.95, 0.95, 1.0)
			radius = 0.4
			gravity = 4.0
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 3.0
	mi.material_override = m
	add_child(mi)

	var trail := CPUParticles3D.new()
	trail.amount = 24
	trail.lifetime = 0.4
	trail.local_coords = false
	trail.mesh = QuadMesh.new()
	(trail.mesh as QuadMesh).size = Vector2(radius * 1.6, radius * 1.6)
	(trail.mesh as QuadMesh).material = Fx.particle_material()
	trail.spread = 180.0
	trail.initial_velocity_max = 0.6
	trail.gravity = Vector3.ZERO
	trail.color_ramp = Fx.ramp(color, Color(color.r, color.g, color.b, 0.0))
	add_child(trail)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.0
	light.omni_range = 4.0 + radius * 4.0
	add_child(light)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		_impact(global_position, null)
		return
	velocity.y -= gravity * delta
	var next := global_position + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(global_position, next)
	q.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		_impact(hit.position, hit.collider)
	else:
		global_position = next


func _impact(pos: Vector3, collider: Object) -> void:
	var parent := get_parent()
	var tree := get_tree()
	match kind:
		"fire":
			if collider and collider.has_method("ignite"):
				collider.ignite()
			Magic.explosion(tree, pos, 2.5, 20.0, true)
			Fx.burst(parent, pos, color, 40, 6.0, 0.6)
		"meteor":
			Magic.explosion(tree, pos, 7.0, 60.0, true)
			Fx.burst(parent, pos, color, 120, 14.0, 1.0, 0.8)
			Fx.burst(parent, pos, Color(0.2, 0.2, 0.2, 0.8), 60, 6.0, 2.0, 1.0)
		"ice":
			if collider and collider.has_method("chill"):
				collider.chill(8.0)
			Magic.explosion(tree, pos, 2.0, 0.0, false, 6.0)
			Fx.burst(parent, pos, color, 30, 4.0, 0.7)
		"steam":
			Magic.explosion(tree, pos, 6.0, 45.0, false, 0.0, true)
			Fx.burst(parent, pos, Color(1, 1, 1, 0.7), 100, 10.0, 1.4, 1.2)
	queue_free()
