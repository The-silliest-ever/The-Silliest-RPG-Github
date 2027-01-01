extends Node3D

@export var icon: Texture2D

@onready var anim_player: AnimationPlayer = $AnimationPlayer
@onready var prompt: Label3D = %EtoInt
@export var turn_speed: float = 8.0
var playerRef: Node3D = null
var playerInRange: bool = false


@export var gift_item: Item
var gave_item: bool = false
@export var item_amount: int = 99

func _ready() -> void:
	if prompt:
		prompt.hide()
	else:
		push_warning("yo prompt doesnt exist btw")
	if anim_player.has_animation("ArmatureAction"):
		anim_player.play("ArmatureAction")
	else:
		push_error("!!!! NO IDLE ANIMATION!!! VERY BAD!!!")

func _process(delta: float) -> void:
	if not playerRef:
		return
	var dir: Vector3 = playerRef.global_position - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return
	var target_angle: float = atan2(-dir.z, dir.x)
	rotation.y = lerp_angle(rotation.y, target_angle, turn_speed * delta)

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("Player"):
		playerInRange = true
		playerRef = body
		prompt.show()

func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("Player"):
		playerInRange = false
		playerRef = null
		prompt.hide()
func _unhandled_input(event: InputEvent) -> void:
	if playerInRange and not TextBox.visible and event.is_action_pressed("interact"):
		Dialogue()

func Dialogue() -> void:
	TextBox.choice_selected.connect(_on_choice_selected, CONNECT_ONE_SHOT)
	TextBox.display_dialogue(
		"Yo Wassap I'm Walker, guess what I do?",
		icon,
		["uh like walk", "yo you DEFINITELY run", "I want to leave now"]
	)
	
func _on_choice_selected(index: int) -> void:
	if index == 0:
		if gift_item and not gave_item:
			GameData.add_item(gift_item, item_amount)
			gave_item = true
			var colored_name := "[color=#%s]%s[/color]" % [gift_item.name_color.to_html(false), gift_item.Name]
			TextBox.display_dialogue(
				"YO YOU ACTUALLY GOT IT!! Here is an " + colored_name + " because you are so smart!",
				icon,
				["I'm genius thats why"]
			)
		else:
			TextBox.display_dialogue(
			"I'm all out of apples, sorry. You're still smart tho",
			icon,
			["aw man"]
		)
	# index == 1 ("Bye!") just lets the box close naturally
	if index == 1:
		TextBox.display_dialogue(
			"You MIGHT be stupid",
			icon,
			["Aw man"]
		)
