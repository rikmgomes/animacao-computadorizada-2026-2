class_name CrowdAgent
extends CharacterBody3D

enum State { IDLE, WALK, FLEE }

const STATE_COLORS := {
	State.IDLE: Color(0.6, 0.6, 0.6),
	State.WALK: Color(0.2, 0.8, 0.3),
	State.FLEE: Color(0.9, 0.2, 0.2),
}

# Materiais compartilhados entre todos os agentes (um por estado)
static var _materials: Dictionary = {}

var _indicator: MeshInstance3D

@export_group("Movimento")
@export var walk_speed_range := Vector2(1.0, 1.8)
@export var flee_speed := 4.0
@export var turn_speed := 8.0
@export var idle_time_range := Vector2(1.0, 4.0)
@export var alarm_radius := 10.0

@export_group("Animações")
@export var idle_anim: StringName = &"idle"
@export var walk_anim: StringName = &"walk"
@export var run_anim: StringName = &"run"
## Velocidade (m/s) para a qual o clipe foi feito. Ajuste olhando o foot sliding.
@export var walk_anim_ref_speed := 1.4
@export var run_anim_ref_speed := 4.0
## 0 se o modelo olha para +Z; PI se olha para -Z
@export var model_yaw_offset := 0.0

@onready var nav: NavigationAgent3D = $NavigationAgent3D
@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model.find_child("AnimationPlayer", true, false)

var state: State = State.IDLE:
	set(value):
		state = value
		_update_indicator()
var walk_speed := 1.4
var idle_timer := 0.0

func _ready() -> void:
	# Variação individual: velocidade, escala e fase da animação
	walk_speed = randf_range(walk_speed_range.x, walk_speed_range.y)
	model.scale = Vector3.ONE * randf_range(0.9, 1.1)

	nav.max_speed = flee_speed
	nav.velocity_computed.connect(_on_velocity_computed)

	anim.play(idle_anim)
	anim.seek(randf() * anim.current_animation_length, true)
	_create_indicator()
	_enter_idle()

func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO

	match state:
		State.IDLE:
			idle_timer -= delta
			if idle_timer <= 0.0:
				_pick_new_destination()
		State.WALK, State.FLEE:
			if nav.is_navigation_finished():
				_enter_idle()
			else:
				var next_pos := nav.get_next_path_position()
				desired = next_pos - global_position
				desired.y = 0.0
				desired = desired.normalized() * _current_speed()

	if nav.avoidance_enabled:
		nav.velocity = desired            # o resultado volta em velocity_computed
	else:
		_on_velocity_computed(desired)    # sem avoidance: usa a velocidade desejada

func _on_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	move_and_slide()
	_update_facing(get_physics_process_delta_time())
	_update_animation()

# ---------- Comportamento (máquina de estados) ----------

func _enter_idle() -> void:
	state = State.IDLE
	idle_timer = randf_range(idle_time_range.x, idle_time_range.y)

func _pick_new_destination() -> void:
	var waypoints := get_tree().get_nodes_in_group("waypoints")
	if waypoints.is_empty():
		_enter_idle()
		return
	var wp := waypoints.pick_random() as Node3D
	var jitter := Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
	var map := nav.get_navigation_map()
	nav.target_position = NavigationServer3D.map_get_closest_point(map, wp.global_position + jitter)
	state = State.WALK

## Chamado pelo main.gd via call_group("crowd", "panic", posicao)
func panic(danger_pos: Vector3) -> void:
	if global_position.distance_to(danger_pos) > alarm_radius:
		return
	var away := global_position - danger_pos
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.RIGHT
	var dest := global_position + away.normalized() * 12.0
	nav.target_position = NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), dest)
	state = State.FLEE

func set_avoidance(enabled: bool) -> void:
	nav.avoidance_enabled = enabled

func _current_speed() -> float:
	return flee_speed if state == State.FLEE else walk_speed

# ---------- Visual ----------

func _update_facing(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 0.15:
		var target_yaw := atan2(flat.x, flat.z) + model_yaw_offset
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_speed * delta)

func _update_animation() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.15:
		_play(idle_anim, 1.0)
	elif state == State.FLEE:
		_play(run_anim, speed / run_anim_ref_speed)
	else:
		_play(walk_anim, speed / walk_anim_ref_speed)

func _play(anim_name: StringName, speed_scale: float) -> void:
	if anim.current_animation != anim_name:
		anim.play(anim_name, 0.25)    # 0.25 s de blend entre clipes
	anim.speed_scale = speed_scale

# ---------- Indicador de estado ----------

func _create_indicator() -> void:
	_indicator = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.45
	disc.bottom_radius = 0.45
	disc.height = 0.02
	disc.radial_segments = 24
	disc.rings = 1
	_indicator.mesh = disc
	_indicator.position.y = 0.03    # um pouco acima do chão, para não piscar
	_indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_indicator)           # filho do Agent, não do Model: não gira com o personagem
	_update_indicator()

func _update_indicator() -> void:
	if _indicator == null:
		return
	if not _materials.has(state):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = STATE_COLORS[state]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[state] = mat
	_indicator.material_override = _materials[state]

func set_indicator_visible(show: bool) -> void:
	_indicator.visible = show
