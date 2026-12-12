extends SceneTree
## Tira prints do personagem (precisa de tela; em servidor use xvfb-run).
## Rodar: godot --rendering-driver opengl3 --script res://tests/screenshots.gd

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("user://shot_%s.png" % name)
	print("salvo ", ProjectSettings.globalize_path("user://shot_%s.png" % name))

func _initialize() -> void:
	root.size = Vector2i(960, 540)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await physics_frame
	var p: Player = main.player
	for c in main.get_children():
		if c is Hud:
			c.visible = false
	p.cam_pitch.rotation.x = -0.12
	# de frente
	p.cam_yaw.rotation.y = PI * 0.85
	p.model.rotation.y = 0.0
	for i in 20: await process_frame
	await _shot("frente")
	# andando (de lado)
	p.cam_yaw.rotation.y = PI * 0.5
	Input.action_press("move_left")
	for i in 25: await physics_frame
	await _shot("andando")
	Input.action_release("move_left")
	for i in 30: await physics_frame
	# lançando magia
	p.cam_yaw.rotation.y = PI * 0.25
	p._add_element("ice")
	p._add_element("wind")
	p._cast()
	for i in 9: await physics_frame
	await _shot("lancando")
	# 3ª pessoa normal, por trás
	p.cam_yaw.rotation.y = 0.0
	p.cam_pitch.rotation.x = -0.2
	for i in 30: await physics_frame
	await _shot("terceira_pessoa")
	# 1ª pessoa
	p._set_view(false)
	p.cam_pitch.rotation.x = -0.25
	for i in 30: await physics_frame
	await _shot("primeira_pessoa")
	p._cast()
	for i in 8: await physics_frame
	await _shot("primeira_pessoa_lancando")
	# paisagens
	p._set_view(true)
	for spot in [["paisagem", Vector3(-30, 0, 40), 2.4, -0.1], ["floresta", Vector3(45, 0, -35), 0.8, -0.05], ["lago", Vector3(0, 0, 0), 0.0, -0.15]]:
		var pos: Vector3 = spot[1]
		if spot[0] == "lago":
			pos = _find_shore(main)
		p.global_position = pos + Vector3.UP * (main.height_at(pos.x, pos.z) + 0.5)
		p.velocity = Vector3.ZERO
		p.cam_yaw.rotation.y = spot[2]
		p.cam_pitch.rotation.x = spot[3]
		for i in 40: await physics_frame
		await _shot(spot[0])
	quit(0)


func _find_shore(main: Node) -> Vector3:
	for r in range(30, 120, 3):
		for a in 24:
			var x := cos(a * TAU / 24.0) * r
			var z := sin(a * TAU / 24.0) * r
			var h: float = main.height_at(x, z)
			if h > Magic.WATER_LEVEL + 0.5 and h < Magic.WATER_LEVEL + 1.5 and main.height_at(x * 1.15, z * 1.15) < Magic.WATER_LEVEL - 1.0:
				return Vector3(x, 0, z)
	return Vector3.ZERO
