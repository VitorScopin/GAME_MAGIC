extends SceneTree
## Teste rápido sem tela: carrega o mundo, lança todas as magias e checa que nada quebrou.
## Rodar: godot --headless --script res://tests/smoke_test.gd

func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	for i in 60:
		await physics_frame
	var p: Player = main.player
	var props_before := get_nodes_in_group("magic").size()
	print("objetos mágicos: ", props_before)
	var combos := [["fire"], ["ice"], ["wind"], ["fire", "fire"], ["ice", "ice"],
		["wind", "wind"], ["fire", "ice"], ["fire", "wind"], ["ice", "wind"]]
	# mira a pirâmide de caixas
	var target := Vector3(9.5, 2.0, -6.0)
	for c in combos:
		var mix: Array[String] = []
		mix.assign(c)
		var aim := {"position": target, "normal": Vector3.UP, "collider": null}
		var dir := (target - p.hand_position()).normalized()
		Spells.cast(p, mix, p.hand_position(), aim, dir)
		print("lançou ", Spells.spell_name(mix))
		for i in 40:
			await physics_frame
	# telecinese
	p.held = get_nodes_in_group("magic").filter(func(n): return n is MagicProp and not n.freeze)[0]
	for i in 20:
		await physics_frame
	p._throw_held()
	# deixa o fogo espalhar e queimar
	for i in 900:
		await physics_frame
	print("objetos depois: ", get_nodes_in_group("magic").size())
	var burning := get_nodes_in_group("magic").filter(func(n): return n.get("burning") == true).size()
	print("ainda queimando: ", burning)
	print("SMOKE OK")
	quit(0)
