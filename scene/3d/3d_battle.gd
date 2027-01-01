extends Node3D

const RETURN_SCENE := "res://scene/3d/3dWorld.tscn"
const FLOPPA_BATTLE_SCENE: PackedScene = preload("res://scene/CharacterWorld/FloppaBatle.tscn")
const MESSAGE_DELAY := 0.7
const PLAYER_BASE_DODGE := 5.0
const STAGE_LIMIT := 6

@onready var battle_ui: BattleUI = $BattleUi
@onready var spawn_points: Array[Marker3D] = [$spawn1, $spawn2]
@onready var player2_spawn: Marker3D = $player2_spawn

## Each entry: { node, resource, name, hp, max_hp, stats, statuses }.
var enemies: Array[Dictionary] = []
## Each entry: { slot, resource, name, stats, statuses }.
var party: Array[Dictionary] = []
var _active_party_index: int = 0

## True while an action/animation is resolving so stray input is ignored.
var _busy: bool = false


func _ready() -> void:
	battle_ui.action_selected.connect(_on_action_selected)
	_setup_party()
	_load_encountered_enemies()
	var member1 := _member_resource(0)
	var member2 := _member_resource(1)
	if enemies.is_empty():
		battle_ui.setup_battle([], member1, member2)
		battle_ui.show_message("No enemy encountered. Your turn!")
		return
	battle_ui.setup_battle(_enemy_nodes(), member1, member2)
	_begin_party_turn(0)


# ------------------------------------------------------------------ setup
func _setup_party() -> void:
	party.clear()
	var member1: PartyMember = GameData.active_party[0] if GameData.active_party.size() > 0 else null
	party.append({
		"slot": 0,
		"resource": member1,
		"name": member1.name if member1 != null else "Player",
		"stats": _new_stat_dict(),
		"statuses": [],
	})

	var member2: PartyMember = GameData.active_party[1] if GameData.active_party.size() > 1 else null
	if member2 != null:
		if GameData.partymemembrHP <= 0:
			GameData.partymemembrHP = GameData.partmembrMaxHP
		party.append({
			"slot": 1,
			"resource": member2,
			"name": member2.name,
			"stats": _new_stat_dict(),
			"statuses": [],
		})
		if member2.name == "Floppa":
			var floppa_node := FLOPPA_BATTLE_SCENE.instantiate() as Node3D
			add_child(floppa_node)
			floppa_node.global_position = player2_spawn.global_position


func _member_resource(slot_index: int) -> PartyMember:
	if slot_index >= 0 and slot_index < GameData.active_party.size():
		return GameData.active_party[slot_index]
	return null


func _enemy_nodes() -> Array:
	var nodes: Array = []
	for enemy in enemies:
		nodes.append(enemy["node"])
	return nodes


func _new_stat_dict() -> Dictionary:
	return {
		StatModifier.StatType.ATTACK: 0,
		StatModifier.StatType.DEFENSE: 0,
		StatModifier.StatType.SPECIAL_ATTACK: 0,
		StatModifier.StatType.SPECIAL_DEFENSE: 0,
	}


func _load_encountered_enemies() -> void:
	var resource: EnemyResource = GameData.current_enemy
	if resource == null or resource.strippedScene == null:
		# Load default enemy if none set
		var default_res := load("res://EnemyResource/Slime.tres")
		if default_res == null:
			push_error("No default enemy resource found. Place EnemyResource/Slime.tres in the project.")
			return
		resource = default_res
	GameData.current_enemy = resource
	var node: Node3D = resource.strippedScene.instantiate()
	add_child(node)
	node.global_position = spawn_points[0].global_position
	var max_hp: int = resource.MaxHp
	enemies.append({
		"node": node,
		"resource": resource,
		"name": resource.Name,
		"hp": max_hp,
		"max_hp": max_hp,
		"stats": _new_stat_dict(),
		"statuses": [],
	})


# ------------------------------------------------------------------ turns
func _begin_party_turn(start_index: int) -> void:
	if _check_victory():
		return
	for i in range(start_index, party.size()):
		var member: Dictionary = party[i]
		var slot: int = member["slot"]
		if _get_member_hp(slot) <= 0:
			continue
		_tick_statuses(member["statuses"], func(value: int): _set_member_hp(slot, _get_member_hp(slot) - value))
		_update_all_hp()
		battle_ui.update_status_icons(party[0]["statuses"], _primary_enemy_statuses())
		if _get_member_hp(slot) <= 0:
			if _all_party_defeated():
				_defeat()
				return
			continue
		_active_party_index = i
		var turn_text := "Your turn!" if slot == 0 else "%s's turn!" % member["name"]
		battle_ui.show_message(turn_text)
		_busy = false
		battle_ui.show_attack_menu(slot)
		return

	if _all_party_defeated():
		_defeat()
		return
	await _run_enemies_round()


func _on_action_selected(attack: AttackResource, target: Node3D) -> void:
	if _busy:
		return
	var enemy_index := _index_of_node(target)
	if enemy_index == -1:
		return
	_busy = true
	battle_ui.hide_attack_menu()
	await _party_member_attack(_active_party_index, attack, enemy_index)
	if _check_victory():
		return
	if _has_living_party_from(_active_party_index + 1):
		await _begin_party_turn(_active_party_index + 1)
		return
	await _run_enemies_round()


func _run_enemies_round() -> void:
	await _enemies_turn()
	if _all_party_defeated():
		_defeat()
		return
	await _begin_party_turn(0)

func _get_evasion_message(
	attack: AttackResource,
	attacker_name: String,
	defender_name: String,
	base_dodge: float,
	defender_statuses: Array
) -> String:
	if _roll_miss(attack):
		return "%s attack missed!" %attacker_name
	if _roll_dodge(base_dodge, defender_statuses):
		return "%s dodged the attack!" %defender_name 
	return ""

# ------------------------------------------------------------------ player
func _party_member_attack(party_index: int, attack: AttackResource, enemy_index: int) -> void:
	var member: Dictionary = party[party_index]
	var slot: int = member["slot"]
	var member_name: String = member["name"]
	var enemy: Dictionary = enemies[enemy_index]

	battle_ui.show_message("%s used %s!" % [member_name, attack.name])
	await _wait(MESSAGE_DELAY)

	if attack.heal_amount <= 0:
		var evasion_msg := _get_evasion_message(attack, member_name, enemy["name"], enemy["resource"].dodge_chance, enemy["statuses"])
		if evasion_msg != "":
			battle_ui.show_message(evasion_msg)
			await _wait(MESSAGE_DELAY)
			return

	if attack.heal_amount > 0:
		_set_member_hp(slot, _get_member_hp(slot) + attack.heal_amount)

	if attack.damage > 0:
		var damage := _calculate_damage(
			member["stats"], enemy["stats"], attack, _enemy_defense(enemy["resource"], attack), GameData.strength,
		)
		_damage_enemy(enemy_index, damage)

	_apply_statuses(attack.target_statuses, enemy["statuses"])
	_apply_statuses(attack.self_statuses, member["statuses"])
	_apply_stat_changes(attack, enemy["stats"], member["stats"])

	_update_all_hp()
	battle_ui.update_status_icons(party[0]["statuses"], _primary_enemy_statuses())

	if enemy["hp"] <= 0:
		await _defeat_enemy(enemy_index)


# ------------------------------------------------------------------ enemy
func _enemies_turn() -> void:
	for i in range(enemies.size()):
		if _all_party_defeated():
			return
		var enemy: Dictionary = enemies[i]
		if enemy["hp"] <= 0:
			continue
		# Damage-over-time statuses tick at the start of the enemy's turn.
		_tick_statuses(enemy["statuses"], func(value: int): _damage_enemy(i, value))
		_update_all_hp()
		battle_ui.update_status_icons(party[0]["statuses"], _primary_enemy_statuses())
		if enemy["hp"] <= 0:
			await _defeat_enemy(i)
			continue
		await _enemy_attack(enemy)
		if _all_party_defeated():
			return


func _enemy_attack(enemy: Dictionary) -> void:
	var living_indices := _living_party_indices()
	if living_indices.is_empty():
		return
	var target_index: int = living_indices.pick_random()
	var target_member: Dictionary = party[target_index]
	var target_slot: int = target_member["slot"]
	var target_name: String = target_member["name"]

	var resource: EnemyResource = enemy["resource"]
	var attack: AttackResource = null
	if resource.attacks.size() > 0:
		attack = resource.attacks.pick_random()

	battle_ui.show_message("%s's turn!" % enemy["name"], Color(1.0, 0.35, 0.35))
	await _wait(MESSAGE_DELAY)

	if attack == null:
		_set_member_hp(target_slot, _get_member_hp(target_slot) - 5)
		_update_all_hp()
		return

	if attack.heal_amount <= 0:
		var evasion_msg := _get_evasion_message(attack, enemy["name"], target_name, PLAYER_BASE_DODGE, target_member["statuses"])
		if evasion_msg != "":
			battle_ui.show_message(evasion_msg)
			await _wait(MESSAGE_DELAY)
			return

	if attack.heal_amount > 0:
		enemy["hp"] = mini(enemy["max_hp"], enemy["hp"] + attack.heal_amount)

	if attack.damage > 0:
		var damage := _calculate_damage(enemy["stats"], target_member["stats"], attack, GameData.defense, _enemy_attack_stat(resource, attack))
		_set_member_hp(target_slot, _get_member_hp(target_slot) - damage)

	_apply_statuses(attack.target_statuses, target_member["statuses"])
	_apply_statuses(attack.self_statuses, enemy["statuses"])
	_apply_stat_changes(attack, target_member["stats"], enemy["stats"])

	_update_all_hp()
	battle_ui.update_status_icons(party[0]["statuses"], _primary_enemy_statuses())


# ------------------------------------------------------------------ combat calc (calc is short for calculator btw)
func _calculate_damage(
	attacker_stats: Dictionary, defender_stats: Dictionary, attack: AttackResource, defender_defense: float, attacker_power: float = 0.0
) -> int:
	var attack_mod := _stat_multiplier(attacker_stats[StatModifier.StatType.ATTACK])
	var defense_mod := _stat_multiplier(defender_stats[StatModifier.StatType.DEFENSE])
	var effective_damage := int((attack.damage +attacker_power * 0.2) * attack_mod)
	var effective_defense := int(defender_defense * defense_mod)
	return maxi(1, effective_damage - int(effective_defense * 0.1))


func _enemy_defense(resource: EnemyResource, attack: AttackResource) -> float:
	if attack.type == AttackResource.AttackCategory.SPECIAL:
		return resource.Special_Defense_stat
	return resource.Defense_stat

func _enemy_attack_stat(resource: EnemyResource, attack: AttackResource) -> float:
	if attack.type == AttackResource.AttackCategory.SPECIAL:
		return resource.Special_stat
	return resource.Physical_stat

func _stat_multiplier(stage: int) -> float:
	if stage > 0:
		return 1.0 + stage * 0.25
	if stage < 0:
		return 1.0 / (1.0 + absi(stage) * 0.25)
	return 1.0


func _roll_miss(attack: AttackResource) -> bool:
	if attack == null or attack.miss_chance <= 0:
		return false
	return randf() * 100.0 < attack.miss_chance


func _roll_dodge(base_dodge: float, statuses: Array) -> bool:
	var dodge := base_dodge
	for status in statuses:
		if status["type"] == StatusEffectData.StatusType.GROOVY:
			dodge += 20.0
			break
	return randf() * 100.0 < dodge


# ------------------------------------------------------------------ effects
func _apply_statuses(new_statuses: Array, target: Array) -> void:
	for data in new_statuses:
		if data == null or data.type == StatusEffectData.StatusType.NONE:
			continue
		target.append({"type": data.type, "duration": data.duration, "value": data.value})


func _apply_stat_changes(attack: AttackResource, target_stats: Dictionary, self_stats: Dictionary) -> void:
	for mod in attack.buffs_target:
		_shift_stage(target_stats, mod, 1)
	for mod in attack.debuffs_target:
		_shift_stage(target_stats, mod, -1)
	for mod in attack.buffs_self:
		_shift_stage(self_stats, mod, 1)
	for mod in attack.debuffs_self:
		_shift_stage(self_stats, mod, -1)


func _shift_stage(stats: Dictionary, mod: StatModifier, direction: int) -> void:
	if mod == null or mod.stat == StatModifier.StatType.NONE:
		return
	stats[mod.stat] = clampi(stats[mod.stat] + mod.stages * direction, -STAGE_LIMIT, STAGE_LIMIT)


func _tick_statuses(statuses: Array, on_damage: Callable) -> void:
	for i in range(statuses.size() - 1, -1, -1):
		var status: Dictionary = statuses[i]
		if status["type"] == StatusEffectData.StatusType.BURN or status["type"] == StatusEffectData.StatusType.POISON:
			on_damage.call(int(status["value"]))
		status["duration"] = int(status["duration"]) - 1
		if status["duration"] <= 0:
			statuses.remove_at(i)


# ------------------------------------------------------------------ helpers
func _get_member_hp(slot: int) -> int:
	return GameData.player_hp if slot == 0 else GameData.partymemembrHP


func _get_member_max_hp(slot: int) -> int:
	return GameData.player_maxHP if slot == 0 else GameData.partmembrMaxHP


func _set_member_hp(slot: int, value: int) -> void:
	var clamped := clampi(value, 0, _get_member_max_hp(slot))
	if slot == 0:
		GameData.player_hp = clamped
	else:
		GameData.partymemembrHP = clamped


func _living_party_indices() -> Array[int]:
	var indices: Array[int] = []
	for i in range(party.size()):
		if _get_member_hp(party[i]["slot"]) > 0:
			indices.append(i)
	return indices


func _has_living_party_from(start_index: int) -> bool:
	for i in range(start_index, party.size()):
		if _get_member_hp(party[i]["slot"]) > 0:
			return true
	return false


func _all_party_defeated() -> bool:
	return _living_party_indices().is_empty()


func _damage_enemy(index: int, amount: int) -> void:
	var enemy: Dictionary = enemies[index]
	enemy["hp"] = maxi(0, enemy["hp"] - amount)


func _update_all_hp() -> void:
	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i]
		if enemy["hp"] > 0:
			battle_ui.update_enemy_hp(i, enemy["hp"], enemy["max_hp"], enemy["name"])
	if not enemies.is_empty():
		GameData.current_enemy_hp = enemies[0]["hp"]
	battle_ui.refresh_bars()


func _primary_enemy_statuses() -> Array:
	return enemies[0]["statuses"] if not enemies.is_empty() else []


func _index_of_node(node: Node3D) -> int:
	for i in range(enemies.size()):
		if enemies[i]["node"] == node:
			return i
	return -1


func _defeat_enemy(index: int) -> void:
	var enemy: Dictionary = enemies[index]
	battle_ui.hide_enemy_hp(index)
	var node = enemy["node"]
	if is_instance_valid(node):
		node.queue_free()
	enemy["node"] = null
	await _wait(MESSAGE_DELAY)


func _check_victory() -> bool:
	for enemy in enemies:
		if enemy["hp"] > 0:
			return false
	_victory()
	return true


func _victory() -> void:
	_busy = true
	battle_ui.hide_attack_menu()
	var reward := 0
	var money_reward: int = 0
	for enemy in enemies:
		reward += int(enemy["resource"].XPReward)
		money_reward += int(enemy["resource"].MoneyReward)
	GameData.gain_XP(reward)
	GameData.sillyTokens += money_reward
	if GameData.current_enemy_id != "" and not GameData.defeated_enemies.has(GameData.current_enemy_id):
		GameData.defeated_enemies.append(GameData.current_enemy_id)
	battle_ui.show_message("You won!\n +%d XP, +%d Silly Tokens" % [reward, money_reward], Color(0.84, 0.675, 0.09, 1.0))
	await _wait(1.5)
	SceneTransition.wipe_to_scene(RETURN_SCENE)


func _defeat() -> void:
	_busy = true
	GameData.player_hp = 0
	battle_ui.refresh_bars(false)
	battle_ui.show_death()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
