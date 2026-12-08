extends CharacterBody3D

@export var speed: float = 5.0
@export var follow_distance: float = 2.0
@export var stop_distance: float = 1.5
@export var teleport_distance: float = 15.0

var _player: Node3D = null
var _is_following: bool = false


func _ready() -> void:
	_player = _find_player()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if not is_instance_valid(_player):
		_player = _find_player()

	if is_instance_valid(_player):
		var to_player := _player.global_position - global_position
		var flat_offset := Vector3(to_player.x, 0.0, to_player.z)
		var distance := flat_offset.length()

		if distance > teleport_distance:
			global_position = _player.global_position + Vector3(-follow_distance, 0.2, 0.0)
			velocity.x = 0.0
			velocity.z = 0.0
			_is_following = false
		else:
			if distance > follow_distance:
				_is_following = true
			elif distance <= stop_distance:
				_is_following = false

			if _is_following and distance > 0.05:
				var direction := flat_offset / distance
				var move_speed := speed * (1.2 if distance > 4.0 else 1.0)
				velocity.x = direction.x * move_speed
				velocity.z = direction.z * move_speed

				var look_target := Vector3(_player.global_position.x, global_position.y, _player.global_position.z)
				if not global_position.is_equal_approx(look_target):
					look_at(look_target, Vector3.UP)
			else:
				velocity.x = move_toward(velocity.x, 0.0, speed)
				velocity.z = move_toward(velocity.z, 0.0, speed)
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed)
		velocity.z = move_toward(velocity.z, 0.0, speed)

	move_and_slide()


func _find_player() -> Node3D:
	return get_tree().get_first_node_in_group("Player") as Node3D
