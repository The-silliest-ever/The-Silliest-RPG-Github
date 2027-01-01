extends CanvasLayer

signal choice_selected(index: int)

@onready var text_label: RichTextLabel = $MarginContainer/Box/text
@onready var icon_rect: TextureRect = $MarginContainer/Box/Icon
const option_font: FontFile = preload("res://fonts/PixelForge.otf")

@onready var option_container: VBoxContainer = $MarginContainer/Box/VBoxContainer

var tween: Tween
var current_choices: Array[String] = [] # Declared here to store choices globally

@export var seconds_per_character: float = 0.03

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	hide()

func display_dialogue(dialogue_text: String, speaker_icon: Texture2D = null, choices: Array[String] = []) -> void:
	get_tree().paused = true
	current_choices = choices # Save choices for _show_choices()
	
	for child in option_container.get_children():
		child.queue_free()

	if speaker_icon:
		icon_rect.texture = speaker_icon
		icon_rect.show()
	else:
		icon_rect.hide()

	text_label.text = dialogue_text
	text_label.visible_characters = 0
	show()

	# Typewriter Animation
	if tween and tween.is_running():
		tween.kill()
		
	tween = create_tween()
	var total_chars: int = text_label.get_total_character_count()
	var duration: float = total_chars * seconds_per_character
	tween.tween_property(text_label, "visible_characters", total_chars, duration)
	
	await tween.finished
	_show_choices()

func _input(event: InputEvent) -> void:
	# Optional: Click/Accept to skip typewriter effect and reveal choices immediately
	if visible and event.is_action_pressed("ui_accept"):
		if tween and tween.is_running():
			tween.kill()
			text_label.visible_characters = -1
			_show_choices()

func _show_choices() -> void:
	for i in range(current_choices.size()):
		var btn := Button.new()
		btn.text = current_choices[i]
		btn.custom_minimum_size = Vector2(223, 53)
		btn.add_theme_font_override("font", option_font)
		btn.add_theme_font_size_override("font_size", 31)
		btn.pressed.connect(_on_option_pressed.bind(i))
		option_container.add_child(btn)

func _on_option_pressed(index: int) -> void:
	hide()
	get_tree().paused = false
	choice_selected.emit(index)
