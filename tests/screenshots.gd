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
	p.cam_pitch.rotation.x = -0.15
	for i in 5: await process_frame
	await _shot("costas")
	# de frente: gira a câmera e mantém o modelo olhando para ela
	p.cam_yaw.rotation.y = PI
	p.model.rotation.y = 0.0
	p._face_aim_time = 0.0
	p.spring.spring_length = 2.5
	for i in 8: await process_frame
	await _shot("frente")
	p.cam_yaw.rotation.y = PI * 0.5
	p._add_element("ice")
	p._add_element("wind")
	p.model.play_cast()
	for i in 8: await process_frame
	await _shot("lancando")
	quit(0)
