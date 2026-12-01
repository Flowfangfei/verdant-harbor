class_name CityCameraController
extends RefCounted

var camera: Camera3D
var target := Vector3(0.0, 0.0, 0.0)
var yaw := -0.72
var pitch := -0.78
var distance := 78.0


func setup(value: Camera3D) -> void:
	camera = value
	apply()


func apply() -> void:
	if camera == null:
		return
	var horizontal := cos(pitch) * distance
	var offset := Vector3(sin(yaw) * horizontal, -sin(pitch) * distance, cos(yaw) * horizontal)
	camera.position = target + offset
	camera.look_at(target, Vector3.UP)


func orbit(delta: Vector2) -> void:
	yaw -= delta.x * 0.006
	pitch = clamp(pitch - delta.y * 0.005, -1.32, -0.32)
	apply()


func zoom(amount: float) -> void:
	distance = clamp(distance * (1.0 + amount * 0.1), 24.0, 145.0)
	apply()


func pan(delta: Vector2) -> void:
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	var scale := distance * 0.0015
	target += (right * -delta.x + forward * -delta.y) * scale
	target.x = clamp(target.x, -45.0, 45.0)
	target.z = clamp(target.z, -34.0, 34.0)
	apply()


func keyboard_move(delta: float) -> void:
	var movement := Vector2.ZERO
	if Input.is_key_pressed(KEY_A): movement.x -= 1.0
	if Input.is_key_pressed(KEY_D): movement.x += 1.0
	if Input.is_key_pressed(KEY_W): movement.y -= 1.0
	if Input.is_key_pressed(KEY_S): movement.y += 1.0
	if movement.length_squared() > 0.0:
		pan(movement.normalized() * -360.0 * delta)

