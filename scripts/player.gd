class_name Player
extends CharacterBody3D
## Mago jogável: movimento, câmera 1ª/3ª pessoa, mistura de elementos e telecinese.

const WALK := 6.0
const SPRINT := 10.5
const JUMP := 7.5
const GRAVITY := 20.0
const MAX_MANA := 100.0
const MANA_REGEN := 14.0
const TK_RANGE := 30.0

var mouse_sens := 0.0025
var third_person := true
var mana := MAX_MANA
var mix: Array[String] = ["fire"]
var cooldown := 0.0
var held: RigidBody3D = null
var hold_dist := 4.5
var message := ""
var message_time := 0.0
var spawn_point := Vector3.ZERO

var head: Node3D
var spring: SpringArm3D
var camera: Camera3D
var body_visual: Node3D


func _ready() -> void:
	add_to_group("player")
	floor_snap_length = 0.3
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	body_visual = Node3D.new()
	add_child(body_visual)
	var robe := MeshInstance3D.new()
	var rm := CapsuleMesh.new()
	rm.radius = 0.4
	rm.height = 1.8
	robe.mesh = rm
	robe.position.y = 0.9
	var robe_mat := StandardMaterial3D.new()
	robe_mat.albedo_color = Color(0.25, 0.2, 0.55)
	robe.material_override = robe_mat
	body_visual.add_child(robe)
	var hat := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0
	hm.bottom_radius = 0.45
	hm.height = 0.8
	hat.mesh = hm
	hat.position.y = 2.1
	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.15, 0.1, 0.35)
	hat.material_override = hat_mat
	body_visual.add_child(hat)

	head = Node3D.new()
	head.position.y = 1.6
	add_child(head)
	spring = SpringArm3D.new()
	spring.spring_length = 4.0
	spring.margin = 0.2
	spring.position.x = 0.7
	spring.add_excluded_object(get_rid())
	head.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.current = true
	spring.add_child(camera)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Entrada ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sens)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * mouse_sens, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if held:
					_throw_held()
				else:
					_cast()
			MOUSE_BUTTON_RIGHT:
				_grab()
			MOUSE_BUTTON_WHEEL_UP:
				hold_dist = clampf(hold_dist + 0.5, 2.0, 15.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				hold_dist = clampf(hold_dist - 0.5, 2.0, 15.0)
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_release()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("element_fire"):
		_add_element("fire")
	elif event.is_action_pressed("element_ice"):
		_add_element("ice")
	elif event.is_action_pressed("element_wind"):
		_add_element("wind")
	elif event.is_action_pressed("clear_mix"):
		mix.clear()
		flash("Mistura limpa")
	elif event.is_action_pressed("toggle_camera"):
		third_person = not third_person
		spring.spring_length = 4.0 if third_person else 0.0
		spring.position.x = 0.7 if third_person else 0.0
		body_visual.visible = third_person


func _add_element(e: String) -> void:
	mix.append(e)
	while mix.size() > 2:
		mix.remove_at(0)


func flash(msg: String) -> void:
	message = msg
	message_time = 2.0


# ---------- Movimento ----------

func _physics_process(delta: float) -> void:
	var in_water := global_position.y < Magic.WATER_LEVEL - 0.6
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := SPRINT if Input.is_action_pressed("sprint") else WALK
	if in_water:
		speed *= 0.6
		velocity.y = lerpf(velocity.y, 0.0, 2.0 * delta) - 2.0 * delta
		if Input.is_action_pressed("jump"):
			velocity.y = 4.0
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP

	var accel := 12.0 if is_on_floor() else 2.5
	var w := 1.0 - exp(-accel * delta)
	velocity.x = lerpf(velocity.x, dir.x * speed, w)
	velocity.z = lerpf(velocity.z, dir.z * speed, w)
	move_and_slide()

	# Empurrar objetos com o corpo.
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb and not rb.freeze and rb != held:
			rb.apply_impulse(-c.get_normal() * 1.5, c.get_position() - rb.global_position)

	if global_position.y < -60.0:
		global_position = spawn_point
		velocity = Vector3.ZERO
		flash("Você caiu do mundo!")

	cooldown = maxf(0.0, cooldown - delta)
	if held:
		_update_held(delta)
	else:
		mana = minf(MAX_MANA, mana + MANA_REGEN * delta)
	message_time = maxf(0.0, message_time - delta)


func knockback(v: Vector3) -> void:
	velocity += v


# ---------- Mira e magias ----------

func aim_dir() -> Vector3:
	return -camera.global_transform.basis.z


func aim(max_dist: float = 200.0) -> Dictionary:
	var from := camera.global_position
	var to := from + aim_dir() * max_dist
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var ex: Array[RID] = [get_rid()]
	if held:
		ex.append(held.get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		return hit
	return {"position": to, "normal": Vector3.UP, "collider": null}


func hand_position() -> Vector3:
	var right := camera.global_transform.basis.x
	return head.global_position + aim_dir() * 0.9 + right * 0.35 - Vector3.UP * 0.2


func _cast() -> void:
	if cooldown > 0.0:
		return
	if mix.is_empty():
		flash("Escolha um elemento: 1 Fogo, 2 Gelo, 3 Vento")
		return
	var c := Spells.cost(mix)
	if mana < c:
		flash("Sem mana!")
		return
	mana -= c
	cooldown = 0.3
	Spells.cast(self, mix, hand_position(), aim(), aim_dir())


# ---------- Telecinese ----------

func _grab() -> void:
	var hit := aim(TK_RANGE)
	var rb: RigidBody3D = hit.collider as RigidBody3D
	if rb == null:
		flash("Nada para pegar")
		return
	if rb.freeze:
		flash("Está congelado!")
		return
	held = rb
	hold_dist = clampf(camera.global_position.distance_to(rb.global_position), 2.5, 10.0)


func _release() -> void:
	held = null


func _update_held(delta: float) -> void:
	if not is_instance_valid(held) or held.freeze:
		held = null
		return
	mana -= 5.0 * delta * clampf(held.mass / 20.0, 0.5, 4.0)
	if mana <= 0.0:
		mana = 0.0
		flash("Sem mana para segurar!")
		held = null
		return
	var target := camera.global_position + aim_dir() * hold_dist
	held.linear_velocity = (target - held.global_position) * 10.0
	held.angular_velocity *= 0.9


func _throw_held() -> void:
	if mana < 8.0:
		flash("Sem mana!")
		return
	mana -= 8.0
	var speed := 30.0 / sqrt(maxf(held.mass / 15.0, 1.0))
	held.linear_velocity = aim_dir() * speed
	held = null
