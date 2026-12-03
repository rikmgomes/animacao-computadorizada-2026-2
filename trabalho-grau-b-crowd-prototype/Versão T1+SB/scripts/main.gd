extends Node3D

@export var agent_scene: PackedScene
@export var initial_agents := 40
@export var batch_size := 10

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var agents_root: Node3D = $Agents
@onready var label: Label = $HUD/Label

var avoidance_on := true
var indicators_on := true

func _ready() -> void:
	# Espera a navegação sincronizar com o NavigationServer
	await get_tree().physics_frame
	for i in initial_agents:
		_spawn_agent()

func _process(_delta: float) -> void:
	label.text = "Agentes: %d | FPS: %d | Avoidance: %s\nCinza: parado | Verde: andando | Vermelho: fugindo\n[Clique] alarme  [\u2191/\u2193] +/- %d agentes  [Espa\u00e7o] avoidance  [I] indicadores" % [
		agents_root.get_child_count(), Engine.get_frames_per_second(),
		"ON" if avoidance_on else "OFF", batch_size]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_trigger_alarm(event.position)
	elif event.is_action_pressed("ui_up"):
		for i in batch_size:
			_spawn_agent()
	elif event.is_action_pressed("ui_down"):
		for i in batch_size:
			_remove_agent()
	elif event.is_action_pressed("ui_accept"):
		avoidance_on = not avoidance_on
		for a in agents_root.get_children():
			(a as CrowdAgent).set_avoidance(avoidance_on)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		indicators_on = not indicators_on
		get_tree().call_group("crowd", "set_indicator_visible", indicators_on)

func _spawn_agent() -> void:
	var agent := agent_scene.instantiate() as CrowdAgent
	agents_root.add_child(agent)
	agent.add_to_group("crowd")
	var map := nav_region.get_navigation_map()
	agent.global_position = NavigationServer3D.map_get_random_point(map, 1, true)
	agent.set_avoidance(avoidance_on)
	agent.set_indicator_visible(indicators_on)

func _remove_agent() -> void:
	var n := agents_root.get_child_count()
	if n > 0:
		agents_root.get_child(n - 1).queue_free()

func _trigger_alarm(screen_pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 200.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		get_tree().call_group("crowd", "panic", hit.position)
