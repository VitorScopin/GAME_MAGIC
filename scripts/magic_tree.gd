class_name MagicTree
extends StaticBody3D
## Árvore que pode pegar fogo, congelar e, depois de queimar, cai como um tronco carbonizado.

const BURN_TIME := 12.0

var height := 4.0
var burning := false
var burn_left := 0.0
var frozen_left := 0.0
var _leaves_mat: StandardMaterial3D
var _trunk_mat: StandardMaterial3D
var _fire: CPUParticles3D
var _spread_timer := 0.0
var _leaf_color := Color(0.2, 0.5, 0.18)


func _ready() -> void:
	add_to_group("magic")
	_leaf_color = _leaf_color.lerp(Color(0.35, 0.55, 0.15), randf())
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.25
	tm.bottom_radius = 0.4
	tm.height = height
	trunk.mesh = tm
	trunk.position.y = height / 2.0
	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.4, 0.27, 0.15)
	trunk.material_override = _trunk_mat
	add_child(trunk)

	var leaves := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.0
	lm.bottom_radius = height * 0.5
	lm.height = height * 1.1
	leaves.mesh = lm
	leaves.position.y = height * 1.15
	_leaves_mat = StandardMaterial3D.new()
	_leaves_mat.albedo_color = _leaf_color
	leaves.material_override = _leaves_mat
	add_child(leaves)

	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.4
	cs.height = height
	col.shape = cs
	col.position.y = height / 2.0
	add_child(col)


func ignite() -> void:
	if frozen_left > 0.0:
		frozen_left = 0.0
		_refresh()
		return
	if burning:
		return
	burning = true
	burn_left = BURN_TIME
	_spread_timer = 1.0
	_fire = Fx.fire_emitter(Vector3(height * 0.35, height * 0.5, height * 0.35))
	_fire.amount = 60
	_fire.position.y = height
	add_child(_fire)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.1)
	light.light_energy = 3.0
	light.omni_range = 9.0
	light.position.y = height
	add_child(light)


func chill(t: float) -> void:
	if burning:
		extinguish()
		return
	frozen_left = maxf(frozen_left, t)
	_refresh()


func thaw() -> void:
	frozen_left = 0.0
	_refresh()


func extinguish() -> void:
	if not burning:
		return
	burning = false
	for c in get_children():
		if c is CPUParticles3D or c is OmniLight3D:
			c.queue_free()
	_fire = null


func _physics_process(delta: float) -> void:
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			_refresh()
	if not burning:
		return
	burn_left -= delta
	_spread_timer -= delta
	var t := 1.0 - burn_left / BURN_TIME
	_leaves_mat.albedo_color = _leaf_color.lerp(Color(0.1, 0.07, 0.05), t)
	_trunk_mat.albedo_color = Color(0.4, 0.27, 0.15).lerp(Color(0.08, 0.06, 0.05), t)
	if _spread_timer <= 0.0:
		_spread_timer = 1.0
		for n in Magic.nodes_in_radius(get_tree(), global_position, height * 1.1):
			if n != self and n.has_method("ignite") and randf() < 0.35:
				n.ignite()
	if burn_left <= 0.0:
		_collapse()


## A copa vira cinzas e o tronco carbonizado cai com física.
func _collapse() -> void:
	Fx.burst(get_parent(), global_position + Vector3.UP * height, Color(0.15, 0.15, 0.15, 0.8), 60, 3.0, 2.0, 0.8)
	var burnt := MagicProp.make("cylinder", Vector3(0.6, height, 0.6), MagicProp.Mat.WOOD)
	burnt.base_color = Color(0.12, 0.09, 0.07)
	get_parent().add_child(burnt)
	burnt.global_position = global_position + Vector3.UP * (height / 2.0)
	burnt.rotation = Vector3(randf_range(-0.15, 0.15), randf() * TAU, randf_range(-0.15, 0.15))
	burnt.apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * burnt.mass)
	queue_free()


func _refresh() -> void:
	if frozen_left > 0.0:
		_leaves_mat.albedo_color = _leaf_color.lerp(Color(0.85, 0.95, 1.0), 0.75)
	elif not burning:
		_leaves_mat.albedo_color = _leaf_color
