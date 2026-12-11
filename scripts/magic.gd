class_name Magic
extends RefCounted
## Funções compartilhadas pelo sistema de magia: afetar objetos em área ou em cone.
## Qualquer nó no grupo "magic" pode reagir implementando:
##   ignite()            -> pega fogo / derrete / esquenta
##   chill(segundos)     -> congela / apaga fogo
##   thaw()              -> descongela
##   extinguish()        -> apaga fogo

const WATER_LEVEL := -3.0


static func nodes_in_radius(tree: SceneTree, pos: Vector3, radius: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in tree.get_nodes_in_group("magic"):
		var n3 := n as Node3D
		if n3 and is_instance_valid(n3) and n3.global_position.distance_to(pos) <= radius:
			out.append(n3)
	return out


## Explosão radial. force é o impulso no centro, caindo até 0 na borda.
static func explosion(tree: SceneTree, pos: Vector3, radius: float, force: float,
		set_fire: bool = false, chill_time: float = 0.0, steam: bool = false) -> void:
	for n in nodes_in_radius(tree, pos, radius):
		var d := n.global_position - pos
		var falloff := 1.0 - clampf(d.length() / radius, 0.0, 1.0)
		if steam:
			if n.has_method("extinguish"):
				n.extinguish()
			if n.has_method("thaw"):
				n.thaw()
		if set_fire and n.has_method("ignite"):
			n.ignite()
		if chill_time > 0.0 and n.has_method("chill"):
			n.chill(chill_time)
		var rb := n as RigidBody3D
		if rb and not rb.freeze:
			var dir := (d + Vector3.UP * 0.6).normalized()
			rb.apply_central_impulse(dir * force * falloff * _mass_factor(rb))
	_push_player(tree, pos, radius, force * 0.12, Vector3.ZERO)


## Cone a partir de origin na direção dir (normalizada).
static func cone(tree: SceneTree, origin: Vector3, dir: Vector3, length: float, angle_deg: float,
		force: float, set_fire: bool = false, chill_time: float = 0.0) -> void:
	var cos_a := cos(deg_to_rad(angle_deg))
	for n in nodes_in_radius(tree, origin, length):
		var d := n.global_position - origin
		if d.length() < 0.01:
			continue
		if d.normalized().dot(dir) < cos_a:
			continue
		var falloff := 1.0 - clampf(d.length() / length, 0.0, 1.0) * 0.6
		if set_fire and n.has_method("ignite"):
			n.ignite()
		if chill_time > 0.0 and n.has_method("chill"):
			n.chill(chill_time)
		var rb := n as RigidBody3D
		if rb and not rb.freeze:
			rb.apply_central_impulse((dir + Vector3.UP * 0.25).normalized() * force * falloff * _mass_factor(rb))


## Objetos leves voam mais, mas objetos pesados ainda se mexem.
static func _mass_factor(rb: RigidBody3D) -> float:
	return sqrt(maxf(rb.mass, 1.0))


static func _push_player(tree: SceneTree, pos: Vector3, radius: float, force: float, _dir: Vector3) -> void:
	for p in tree.get_nodes_in_group("player"):
		var p3 := p as Node3D
		var d := p3.global_position + Vector3.UP - pos
		if d.length() < radius and p3.has_method("knockback"):
			var falloff := 1.0 - d.length() / radius
			p3.knockback((d.normalized() + Vector3.UP * 0.5).normalized() * force * falloff)
