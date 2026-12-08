extends CanvasLayer

# Global screen transitions callable from any script via the SceneTransition autoload.

 #Easily copy-able transitions (Anything past the open parenthesis you should paste the scene u want to go to)
 #WIPE:  SceneTransition.wipe_to_scene(
 #SPOTLIGHT: SceneTransition.spotlight_to_scene(
 #FADE: SceneTransition.fade_to_scene("SCENE", 0.5, 0.5)   (custom peramiters)



const BATTLE_PAUSE_DURATION := 1.0
const BATTLE_ZOOM_DURATION := 0.55
const BATTLE_FADE_DELAY := 0.2
const BATTLE_FADE_OUT_DURATION := 0.35
const BATTLE_FADE_IN_DURATION := 0.35
const WIPE_DURATION := 0.45
const FADE_DURATION := 0.4
const SPOTLIGHT_DURATION := 0.55
const SPOTLIGHT_SMOOTHNESS := 0.02

const SPOTLIGHT_SHADER_CODE := """
shader_type canvas_item;

uniform vec2 center = vec2(0.5, 0.5);
uniform float radius : hint_range(-0.2, 2.5) = 1.5;
uniform float smoothness : hint_range(0.001, 0.2) = 0.02;
uniform float aspect_ratio = 1.777778;

void fragment() {
	vec2 diff = UV - center;
	diff.x *= aspect_ratio;
	float dist = length(diff);
	float alpha = smoothstep(radius - smoothness, radius + smoothness, dist);
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
"""

var is_transitioning: bool = false
var _overlay: ColorRect
var _spotlight_overlay: ColorRect
var _spotlight_material: ShaderMaterial


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_overlay = _create_overlay()
	_spotlight_overlay = _create_overlay()

	var shader := Shader.new()
	shader.code = SPOTLIGHT_SHADER_CODE
	_spotlight_material = ShaderMaterial.new()
	_spotlight_material.shader = shader
	_spotlight_material.set_shader_parameter("smoothness", SPOTLIGHT_SMOOTHNESS)
	_spotlight_overlay.material = _spotlight_material

	get_viewport().size_changed.connect(_sync_overlay_size)
	_sync_overlay_size()


func _create_overlay() -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color.BLACK
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	rect.visible = false
	add_child(rect)
	return rect


func _sync_overlay_size() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if is_instance_valid(_overlay):
		_overlay.size = viewport_size
	if is_instance_valid(_spotlight_overlay):
		_spotlight_overlay.size = viewport_size


func _begin_transition(overlay: ColorRect) -> bool:
	if is_transitioning:
		return false
	is_transitioning = true
	_sync_overlay_size()
	overlay.position = Vector2.ZERO
	overlay.modulate.a = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = true
	return true


func _swap_scene(scene: Variant) -> bool:
	get_tree().paused = false
	var err := ERR_INVALID_PARAMETER
	if scene is PackedScene:
		err = get_tree().change_scene_to_packed(scene)
	elif scene is String:
		err = get_tree().change_scene_to_file(scene)
	else:
		push_error("SceneTransition: scene must be a res:// String path or PackedScene.")
		return false

	if err != OK:
		push_error("SceneTransition: failed to load scene (%s), error %d." % [str(scene), err])
		return false

	await get_tree().process_frame
	await get_tree().process_frame
	_sync_overlay_size()
	return true


func _finish_transition() -> void:
	for rect in [_overlay, _spotlight_overlay]:
		if is_instance_valid(rect):
			rect.visible = false
			rect.position = Vector2.ZERO
			rect.modulate.a = 0.0
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	is_transitioning = false


func _new_process_tween(parallel: bool = false) -> Tween:
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if parallel:
		tween.set_parallel(true)
	return tween


## Pauses the game briefly, zooms the active camera into the encounter, fades to black,
## switches to the target scene, and fades back in.
func transition_to_battle(scene: Variant, focus_target: Node3D = null) -> void:
	if not _begin_transition(_overlay):
		return
	_overlay.modulate.a = 0.0

	get_tree().paused = true
	await get_tree().create_timer(BATTLE_PAUSE_DURATION, true).timeout

	var camera := get_viewport().get_camera_3d()
	var zoom_tween := _new_process_tween(true)

	if is_instance_valid(camera):
		var target_fov := minf(camera.fov * 0.35, 28.0)
		zoom_tween.tween_property(camera, "fov", target_fov, BATTLE_ZOOM_DURATION) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if is_instance_valid(focus_target):
			var target_pos := camera.global_position.lerp(focus_target.global_position + Vector3(0.0, 0.8, 0.0), 0.35)
			zoom_tween.tween_property(camera, "global_position", target_pos, BATTLE_ZOOM_DURATION) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	zoom_tween.tween_property(_overlay, "modulate:a", 1.0, BATTLE_FADE_OUT_DURATION) \
		.set_delay(BATTLE_FADE_DELAY) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	await zoom_tween.finished

	if await _swap_scene(scene):
		var fade_in := _new_process_tween()
		fade_in.tween_property(_overlay, "modulate:a", 0.0, BATTLE_FADE_IN_DURATION) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await fade_in.finished

	_finish_transition()


## Fades to black, switches scenes, and fades back in.
func fade_to_scene(
	scene: Variant,
	fade_out_duration: float = FADE_DURATION,
	fade_in_duration: float = FADE_DURATION
) -> void:
	if not _begin_transition(_overlay):
		return
	_overlay.modulate.a = 0.0

	var fade_out := _new_process_tween()
	fade_out.tween_property(_overlay, "modulate:a", 1.0, fade_out_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await fade_out.finished

	if await _swap_scene(scene):
		var fade_in := _new_process_tween()
		fade_in.tween_property(_overlay, "modulate:a", 0.0, fade_in_duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await fade_in.finished

	_finish_transition()


## Wipes a black rectangle onto the screen from the right, changes scenes,
## then continues wiping it off to the left.
func wipe_to_scene(scene: Variant, wipe_duration: float = WIPE_DURATION) -> void:
	if not _begin_transition(_overlay):
		return

	_overlay.position = Vector2(_overlay.size.x, 0.0)

	var wipe_in := _new_process_tween()
	wipe_in.tween_property(_overlay, "position:x", 0.0, wipe_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await wipe_in.finished

	if await _swap_scene(scene):
		var wipe_out := _new_process_tween()
		wipe_out.tween_property(_overlay, "position:x", -_overlay.size.x, wipe_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		await wipe_out.finished

	_finish_transition()


## Closes a circular spotlight (iris wipe) onto the screen center or an optional target
## (Node3D, Node2D, Control, screen pixel Vector2, or normalized 0..1 UV Vector2),
## switches scenes, then opens the spotlight back up.
func spotlight_to_scene(
	scene: Variant,
	focus_point: Variant = null,
	close_duration: float = SPOTLIGHT_DURATION,
	open_duration: float = SPOTLIGHT_DURATION
) -> void:
	if not _begin_transition(_spotlight_overlay):
		return

	var close_center := _resolve_spotlight_uv(focus_point)
	var close_max_radius := _max_radius_for_center(close_center)
	_apply_spotlight_params(close_center, close_max_radius)

	var close_tween := _new_process_tween()
	close_tween.tween_method(
		func(r: float) -> void: _spotlight_material.set_shader_parameter("radius", r),
		close_max_radius,
		-SPOTLIGHT_SMOOTHNESS,
		close_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await close_tween.finished

	if await _swap_scene(scene):
		var open_center := Vector2(0.5, 0.5)
		var open_max_radius := _max_radius_for_center(open_center)
		_apply_spotlight_params(open_center, -SPOTLIGHT_SMOOTHNESS)

		var open_tween := _new_process_tween()
		open_tween.tween_method(
			func(r: float) -> void: _spotlight_material.set_shader_parameter("radius", r),
			-SPOTLIGHT_SMOOTHNESS,
			open_max_radius,
			open_duration
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await open_tween.finished

	_finish_transition()


func _apply_spotlight_params(center_uv: Vector2, radius: float) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	_spotlight_material.set_shader_parameter("center", center_uv)
	_spotlight_material.set_shader_parameter("aspect_ratio", aspect)
	_spotlight_material.set_shader_parameter("radius", radius)


func _max_radius_for_center(center_uv: Vector2) -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var max_dx := maxf(center_uv.x, 1.0 - center_uv.x) * aspect
	var max_dy := maxf(center_uv.y, 1.0 - center_uv.y)
	return sqrt(max_dx * max_dx + max_dy * max_dy) + SPOTLIGHT_SMOOTHNESS + 0.02


func _resolve_spotlight_uv(focus_point: Variant) -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector2(0.5, 0.5)

	var screen_pos: Variant = null
	if focus_point is Vector2:
		if focus_point.x >= 0.0 and focus_point.x <= 1.0 and focus_point.y >= 0.0 and focus_point.y <= 1.0:
			return focus_point
		screen_pos = focus_point
	elif focus_point is Node3D and is_instance_valid(focus_point):
		var camera := get_viewport().get_camera_3d()
		if is_instance_valid(camera) and not camera.is_position_behind(focus_point.global_position):
			screen_pos = camera.unproject_position(focus_point.global_position)
	elif focus_point is Control and is_instance_valid(focus_point):
		screen_pos = focus_point.get_global_rect().get_center()
	elif focus_point is Node2D and is_instance_valid(focus_point):
		screen_pos = focus_point.get_global_transform_with_canvas().origin

	if screen_pos is Vector2:
		return (screen_pos / viewport_size).clamp(Vector2.ZERO, Vector2.ONE)
	return Vector2(0.5, 0.5)
