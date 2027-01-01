extends CharacterBody3D


@export var walkSpeed: float = 5.0
@export var sprintSpeed: float = 9.0
@export var coyoteTime: float = 0.12
var _coyoteTimer: float = 0.0
@export var accel: float = 25.0
const JUMP_VELOCITY = 4.5


func _physics_process(delta: float) -> void:
	# 1. Floor check: refill coyote timer on the ground, apply gravity & count down in the air
	if is_on_floor():
		_coyoteTimer = coyoteTime
	else:
		velocity += get_gravity() * delta
		_coyoteTimer = maxf(0.0, _coyoteTimer - delta)

	# 2. Jump: allowed on the floor OR right after walking off a ledge
	if Input.is_action_just_pressed("jump") and _coyoteTimer > 0.0:
		velocity.y = JUMP_VELOCITY
		_coyoteTimer = 0.0 # Use it up so we can't jump again in mid-air

	# 3. Pick our top speed for this frame (sprint if held, otherwise walk)
	var currentSpeed: float = walkSpeed
	if Input.is_action_pressed("sprint"):
		currentSpeed = sprintSpeed

	# 4. Figure out which way the player is pressing WASD / arrows
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	# 5. Smoothly slide velocity toward (direction * currentSpeed)
	velocity.x = move_toward(velocity.x, direction.x * currentSpeed, accel * delta)
	velocity.z = move_toward(velocity.z, direction.z * currentSpeed, accel * delta)

	move_and_slide()
