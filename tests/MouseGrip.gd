extends RefCounted

## Use the real mouse state as well as the viewport event. A GUI-only push
## would never satisfy the held-button check during the following ticks.
static func edge(viewport: Viewport, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = viewport.get_final_transform() * viewport.get_visible_rect().get_center()
	event.global_position = event.position
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


static func hold(tree: SceneTree, seconds := .9) -> void:
	edge(tree.root,true)
	await tree.create_timer(seconds).timeout
	edge(tree.root,false)
