extends Node

const FLOPPA_WORLD_SCENE: PackedScene = preload("res://scene/CharacterWorld/FloppaWorl.tscn")

var _floppa_instance: Node3D = null


func _ready() -> void:
	GameData.party_updated.connect(_sync_party_followers)
	_sync_party_followers()


func _sync_party_followers() -> void:
	var has_floppa := _is_member_in_active_party("Floppa")

	if has_floppa:
		if not is_instance_valid(_floppa_instance):
			_floppa_instance = FLOPPA_WORLD_SCENE.instantiate() as Node3D
			add_child(_floppa_instance)
			var player := get_tree().get_first_node_in_group("Player") as Node3D
			if is_instance_valid(player):
				_floppa_instance.global_position = player.global_position + Vector3(-1.8, 0.2, 0.5)
	elif is_instance_valid(_floppa_instance):
		_floppa_instance.queue_free()
		_floppa_instance = null


func _is_member_in_active_party(member_name: String) -> bool:
	for member in GameData.active_party:
		if member != null and member.name == member_name:
			return true
	return false
