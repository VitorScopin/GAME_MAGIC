class_name MagicTree
extends StaticBody3D
## Árvore (modelo do Blender) que pega fogo, espalha chamas, congela
## e, depois de queimar, cai como um tronco carbonizado.

const BURN_TIME := 14.0

var kind := "oak"        # oak, pine
var variant := 0
var tree_scale := 1.0
var height := 7.0
var burning := false
var burn_left := 0.0
var frozen_left := 0.0
var _meshes: Array[MeshInstance3D] = []
var _fires: Array[Node] = []
var _spread_timer := 0.0


func _ready() -> void:
	add_to_group("magic")
	var model := Nature.instance(kind, variant)
	model.scale = Vector3.ONE * tree_scale
	add_child(model)
	_meshes = Nature.meshes(model)
	height = (10.5 if kind == "pine" else 6.5) * tree_scale

	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = (0.3 if kind == "pine" else 0.38) * tree_scale
	cs.height = height * 0.7
	col.shape = cs
	col.position.y = height * 0.35
	add_child(col)


var _own_materials := false


## As árvores dividem o mesmo material; ao queimar/congelar, esta ganha uma cópia só dela.
func _set_param(p: String, v: float) -> void:
	if not _own_materials:
		_own_materials = true
		for mi in _meshes:
			mi.material_override = mi.material_override.duplicate()
	for mi in _meshes:
		(mi.material_override as ShaderMaterial).set_shader_parameter(p, v)


func ignite() -> void:
	if frozen_left > 0.0:
		thaw()
		return
	if burning:
		return
	burning = true
	burn_left = BURN_TIME
	_spread_timer = 1.0
	# chamas no tronco e na copa
	for k in 3:
		var t := 0.35 + k * 0.25
		var f := Fx.fire_emitter(Vector3(height * 0.22, height * 0.12, height * 0.22) * (1.2 - t * 0.5))
		f.amount = 50
		f.position.y = height * t
		add_child(f)
		_fires.append(f)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.1)
	light.light_energy = 4.0
	light.omni_range = 12.0
	light.position.y = height * 0.6
	add_child(light)
	_fires.append(light)


func chill(t: float) -> void:
	if burning:
		extinguish()
		return
	frozen_left = maxf(frozen_left, t)
	_set_param("frost", 1.0)


func thaw() -> void:
	frozen_left = 0.0
	_set_param("frost", 0.0)


func extinguish() -> void:
	if not burning:
		return
	burning = false
	for f in _fires:
		f.queue_free()
	_fires.clear()


func _physics_process(delta: float) -> void:
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			thaw()
	if not burning:
		return
	burn_left -= delta
	_spread_timer -= delta
	_set_param("burn", clampf(1.0 - burn_left / BURN_TIME, 0.0, 1.0))
	if _spread_timer <= 0.0:
		_spread_timer = 1.0
		for n in Magic.nodes_in_radius(get_tree(), global_position, height * 0.8):
			if n != self and n.has_method("ignite") and randf() < 0.35:
				n.ignite()
	if burn_left <= 0.0:
		_collapse()


## A copa vira cinzas e o tronco carbonizado cai com física.
func _collapse() -> void:
	Fx.burst(get_parent(), global_position + Vector3.UP * height * 0.7, Color(0.15, 0.15, 0.15, 0.8), 80, 4.0, 2.5, 1.2)
	var trunk_h := height * 0.75
	var burnt := MagicProp.make("cylinder", Vector3(0.6 * tree_scale, trunk_h, 0.6 * tree_scale), MagicProp.Mat.WOOD)
	burnt.base_color = Color(0.15, 0.12, 0.1)
	get_parent().add_child(burnt)
	burnt.global_position = global_position + Vector3.UP * (trunk_h / 2.0)
	burnt.rotation = Vector3(randf_range(-0.15, 0.15), randf() * TAU, randf_range(-0.15, 0.15))
	burnt.apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * burnt.mass)
	queue_free()
