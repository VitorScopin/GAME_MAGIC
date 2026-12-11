class_name Spells
extends RefCounted
## Combinação de elementos. O jogador escolhe até 2 elementos (Fogo, Gelo, Vento)
## e a ordem não importa. Cada combinação vira uma magia diferente.

const ELEMENTS := {
	"fire": {"name": "Fogo", "color": Color(1.0, 0.45, 0.1)},
	"ice": {"name": "Gelo", "color": Color(0.55, 0.85, 1.0)},
	"wind": {"name": "Vento", "color": Color(0.8, 1.0, 0.8)},
}

const SPELLS := {
	"fire": {"name": "Bola de Fogo", "cost": 8.0},
	"ice": {"name": "Estilhaço de Gelo", "cost": 8.0},
	"wind": {"name": "Rajada", "cost": 6.0},
	"fire+fire": {"name": "Meteoro", "cost": 35.0},
	"ice+ice": {"name": "Pilar de Gelo", "cost": 20.0},
	"wind+wind": {"name": "Tornado", "cost": 40.0},
	"fire+ice": {"name": "Explosão de Vapor", "cost": 25.0},
	"fire+wind": {"name": "Tempestade de Fogo", "cost": 22.0},
	"ice+wind": {"name": "Nevasca", "cost": 22.0},
}


static func key_for(mix: Array[String]) -> String:
	if mix.is_empty():
		return ""
	var sorted := mix.duplicate()
	sorted.sort()
	return "+".join(sorted)


static func spell_name(mix: Array[String]) -> String:
	var k := key_for(mix)
	return SPELLS[k].name if SPELLS.has(k) else "—"


static func cost(mix: Array[String]) -> float:
	var k := key_for(mix)
	return SPELLS[k].cost if SPELLS.has(k) else 0.0


## Lança a magia. origin = mão do jogador, aim = ponto mirado, dir = direção da câmera.
static func cast(p: Player, mix: Array[String], origin: Vector3, aim: Dictionary, dir: Vector3) -> void:
	var world := p.get_parent()
	var tree := p.get_tree()
	var target: Vector3 = aim.position
	var to_target := (target - origin).normalized()
	match key_for(mix):
		"fire":
			_shoot(p, "fire", origin, to_target * 32.0)
		"ice":
			_shoot(p, "ice", origin, to_target * 40.0)
		"fire+fire":
			_shoot(p, "meteor", origin + Vector3.UP * 1.0, to_target * 24.0 + Vector3.UP * 4.0)
		"fire+ice":
			_shoot(p, "steam", origin, to_target * 22.0)
		"wind":
			Magic.cone(tree, origin, dir, 14.0, 30.0, 30.0)
			Fx.cone_burst(world, origin, dir, Color(0.85, 1.0, 0.9, 0.5), 14.0, 25.0)
			p.knockback(-dir * 9.0)   # mire para baixo para dar um "super pulo"
		"fire+wind":
			Magic.cone(tree, origin, dir, 13.0, 35.0, 18.0, true)
			Fx.cone_burst(world, origin, dir, Color(1.0, 0.45, 0.1, 0.9), 13.0, 30.0, 140)
			p.knockback(-dir * 3.0)
		"ice+wind":
			Magic.cone(tree, origin, dir, 13.0, 35.0, 10.0, false, 7.0)
			Fx.cone_burst(world, origin, dir, Color(0.85, 0.95, 1.0, 0.9), 13.0, 30.0, 140)
		"ice+ice":
			_ice_pillar(world, aim)
		"wind+wind":
			var t := Tornado.new()
			world.add_child(t)
			t.global_position = _ground_point(aim)


static func _shoot(p: Player, kind: String, origin: Vector3, vel: Vector3) -> void:
	var pr := SpellProjectile.new()
	pr.kind = kind
	pr.velocity = vel
	pr.exclude = [p.get_rid()]
	p.get_parent().add_child(pr)
	pr.global_position = origin


static func _ground_point(aim: Dictionary) -> Vector3:
	return aim.position


## Pilar que sobe do chão rápido: arremessa o que estiver em cima. Derrete com fogo.
static func _ice_pillar(world: Node, aim: Dictionary) -> void:
	var pos: Vector3 = aim.position
	var pillar := MagicProp.make("box", Vector3(1.8, 6.0, 1.8), MagicProp.Mat.ICE)
	pillar.permanent_ice = true
	world.add_child(pillar)
	pillar.global_position = pos - Vector3.UP * 3.2
	var tw := pillar.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(pillar, "global_position", pos + Vector3.UP * 2.6, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(20.0)
	tw.tween_callback(pillar.melt)
	Fx.burst(world, pos, Color(0.8, 0.95, 1.0, 0.9), 40, 6.0, 0.7)
	# Lança para cima o que estiver em cima do ponto (objetos e o próprio jogador).
	for n in Magic.nodes_in_radius(world.get_tree(), pos + Vector3.UP * 2.0, 3.0):
		var rb := n as RigidBody3D
		if rb and rb != pillar and not rb.freeze:
			rb.apply_central_impulse(Vector3.UP * 14.0 * rb.mass)
	for pl in world.get_tree().get_nodes_in_group("player"):
		var d: Vector3 = (pl as Node3D).global_position - pos
		if Vector2(d.x, d.z).length() < 1.5 and d.y > -1.0 and d.y < 3.0:
			pl.knockback(Vector3.UP * 16.0)
