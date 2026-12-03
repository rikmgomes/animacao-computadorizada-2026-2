extends Node3D

enum SimulationMode { AMBIENT, GROUPS, PANIC }

@export_group("Agentes")
@export var agent_scene: PackedScene
@export var group_count := 4
@export var followers_range := Vector2i(3, 5)
@export var independent_agents := 10
@export var batch_size := 10

@export_group("Simulação")
@export var initial_mode := SimulationMode.AMBIENT

@export_group("Pânico")
@export var panic_incident_interval := Vector2(6.0, 12.0) ## Intervalo (s) entre incidentes aleatórios no modo Pânico
@export var panic_initial_delay := 1.5 ## Delay antes do primeiro incidente ao entrar no modo Pânico

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var agents_root: Node3D = $Agents
@onready var label: Label = $HUD/Label

var current_mode := SimulationMode.AMBIENT
var avoidance_on := true
var indicators_on := true
var _panic_timer := 0.0

func _ready() -> void:
	randomize()
	await _wait_for_navigation_map()
	set_mode(initial_mode)

func _process(delta: float) -> void:
	if current_mode == SimulationMode.PANIC and _panic_timer > 0.0:
		_panic_timer -= delta
		if _panic_timer <= 0.0:
			_panic_timer = randf_range(panic_incident_interval.x, panic_incident_interval.y)
			_trigger_random_incident()
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_trigger_alarm(event.position)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: set_mode(SimulationMode.AMBIENT)
			KEY_2: set_mode(SimulationMode.GROUPS)
			KEY_3: set_mode(SimulationMode.PANIC)
			KEY_UP:
				for i in batch_size:
					_spawn_agent(_random_nav_point())
			KEY_DOWN:
				for i in batch_size:
					_remove_agent()
			KEY_SPACE:
				avoidance_on = not avoidance_on
				get_tree().call_group("crowd", "set_avoidance", avoidance_on)
			KEY_I:
				indicators_on = not indicators_on
				get_tree().call_group("crowd", "set_indicator_visible", indicators_on)

func set_mode(new_mode: SimulationMode) -> void:
	current_mode = new_mode
	_panic_timer = 0.0
	for agent in agents_root.get_children():
		if agent is CrowdAgentNew:
			agent.queue_free()
	get_tree().call_group("danger_markers", "queue_free")
	await get_tree().process_frame
	await get_tree().physics_frame
	match current_mode:
		SimulationMode.AMBIENT:
			for i in independent_agents:
				_spawn_agent(_random_nav_point())
		SimulationMode.GROUPS:
			for g in group_count:
				_spawn_group()
			for i in independent_agents:
				_spawn_agent(_random_nav_point())
		SimulationMode.PANIC:
			for i in independent_agents:
				_spawn_agent(_random_nav_point())
			_panic_timer = panic_initial_delay

# ---------- Internos ----------

func _wait_for_navigation_map() -> void:
	var map := nav_region.get_navigation_map()
	for _i in 120:
		if not NavigationServer3D.map_get_regions(map).is_empty():
			await get_tree().physics_frame
			return
		await get_tree().physics_frame

func _update_hud() -> void:
	var fleeing := 0
	var agent_count := 0
	for a in agents_root.get_children():
		if a is CrowdAgentNew:
			agent_count += 1
			if a.state == CrowdAgentNew.State.FLEE:
				fleeing += 1
	var extra := ""
	if current_mode == SimulationMode.PANIC:
		extra = " | Próximo incidente: %.1fs" % maxf(_panic_timer, 0.0)
	label.text = (
		"\n Modo: %s\n Agentes: %d | Fugindo: %d\n FPS: %d%s\n"
		+ "\n Avoidance: %s | Indicadores: %s\n"
		+ "\n Comandos:\n - [1] Ambientação  [2] Grupos  [3] Pânico\n"
		+ " - [Clique] Perigo  [↑/↓] +/- agentes\n"
		+ " - [Espaço] Avoidance  [I] Indicadores"
	) % [
		SimulationMode.find_key(current_mode),
		agent_count,
		fleeing,
		Engine.get_frames_per_second(),
		extra,
		"ON" if avoidance_on else "OFF",
		"ON" if indicators_on else "OFF",
	]

func _spawn_group() -> void:
	var leader := _spawn_agent(_random_nav_point())
	leader.make_leader()
	var followers := randi_range(followers_range.x, followers_range.y)
	for i in followers:
		var follower := _spawn_agent(_nav_point_near(leader.global_position, 2.0))
		follower.join_group(leader)

func _spawn_agent(pos: Vector3) -> CrowdAgentNew:
	var agent := agent_scene.instantiate() as CrowdAgentNew
	agent.position = agents_root.to_local(pos) # posicionar antes de entrar na tree → _ready já vê global_position correta
	agents_root.add_child(agent)
	agent.add_to_group("crowd")
	agent.set_avoidance(avoidance_on)
	agent.set_indicator_visible(indicators_on)
	return agent

func _remove_agent() -> void:
	for i in range(agents_root.get_child_count() - 1, -1, -1):
		var node := agents_root.get_child(i)
		if node is CrowdAgentNew:
			node.queue_free()
			return

func _random_nav_point() -> Vector3:
	return NavigationServer3D.map_get_random_point(
		nav_region.get_navigation_map(), 1, true
	)

func _nav_point_near(center: Vector3, radius: float) -> Vector3:
	var offset := Vector3(randf_range(-radius, radius), 0.0, randf_range(-radius, radius))
	return NavigationServer3D.map_get_closest_point(
		nav_region.get_navigation_map(), center + offset
	)

func _trigger_alarm(screen_pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 200.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		_trigger_alarm_at(hit.position)

func _trigger_alarm_at(pos: Vector3) -> void:
	get_tree().call_group("crowd", "panic", pos)
	_spawn_danger_marker(pos)

func _trigger_random_incident() -> void:
	_trigger_alarm_at(_random_nav_point())

func _spawn_danger_marker(pos: Vector3) -> void:
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	marker.mesh = sphere
	marker.position = pos + Vector3.UP * 0.5
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_to_group("danger_markers")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.15, 0.1, 0.9)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.1, 0.1)
	mat.emission_energy_multiplier = 2.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.material_override = mat
	add_child(marker)
	var tween := create_tween()
	tween.tween_property(marker, "scale", Vector3.ONE * 4.0, 1.5)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 1.5)
	tween.tween_callback(marker.queue_free)
