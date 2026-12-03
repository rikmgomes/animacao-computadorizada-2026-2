class_name CrowdAgentNew
extends CharacterBody3D

enum State { IDLE, WALK, FOLLOW, FLEE, TALK, ACTIVITY }

const STATE_COLORS := {
	State.IDLE: Color(0.6, 0.6, 0.6),
	State.WALK: Color(0.2, 0.8, 0.3),
	State.FOLLOW: Color(0.2, 0.5, 0.95),
	State.FLEE: Color(0.9, 0.2, 0.2),
	State.TALK: Color(0.95, 0.8, 0.2),
	State.ACTIVITY: Color(0.75, 0.55, 0.95),
}

static var _materials: Dictionary = {}

@export_group("Movimento")
@export var walk_speed_range := Vector2(1.0, 1.8)
@export var flee_speed := 4.0
@export var turn_speed := 8.0
@export var idle_time_range := Vector2(1.0, 4.0)
@export var alarm_radius := 10.0

@export_group("Animações")
@export var idle_anim: StringName = &"Idle"
@export var walk_anims: Array[StringName] = [&"Walk", &"Walk_Formal"] ## Uma dessas é sorteada por agente ao spawnar (variação de caminhada)
@export var run_anim: StringName = &"Sprint"
@export var talk_anim: StringName = &"Idle_Talking"
@export var idle_variants: Array[StringName] = [&"Idle_Torch", &"Dance", &"Crouch_Idle"]
@export var walk_anim_ref_speed := 1.4
@export var run_anim_ref_speed := 4.0
@export var model_yaw_offset := 0.0 ## 0 se o modelo olha para +Z; PI se olha para -Z

@export_group("Atividades")
@export var activity_anims: Array[StringName] = [&"Fixing_Kneeling", &"Interact", &"PickUp_Table", &"Push_Loop"]
@export var activity_chance := 0.35
@export var activity_duration := Vector2(2.5, 5.0)
@export var activity_spot_seek_chance := 0.4

@export_group("Grupo")
@export var follow_radius_range := Vector2(1.2, 2.5)
@export var follow_max_speed_factor := 1.6
@export var talk_distance := 3.0
@export var talk_chance := 0.6
@export var leader_wait_radius := 5.0

@export_group("Pânico")
@export var contagion_radius := 4.0
@export var contagion_rate := 0.8
@export var fear_decay := 0.15
@export var panic_threshold := 0.5

@onready var nav: NavigationAgent3D = $NavigationAgent3D
@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model.find_child("AnimationPlayer", true, false)

var state: State = State.IDLE:
	set(value):
		state = value
		_update_indicator()

var walk_speed := 1.4
var idle_timer := 0.0
var fear := 0.0
var leader: CrowdAgentNew = null
var is_leader := false
var follow_offset := Vector3.ZERO
var _indicator: MeshInstance3D
var _current_idle_anim: StringName
var _walk_anim: StringName = &"Walk"
var _current_activity: StringName = &""
var _activity_timer := 0.0
var _talk_partner: CrowdAgentNew = null
var _follow_timer := 0.0
var _contagion_timer := 0.0
var _walk_stall_timer := 0.0
var _walk_timeout := 0.0
var _target_activity_spot: ActivitySpot = null
var _activity_spot: ActivitySpot = null
var _activity_look_dir := Vector3.ZERO
var _ready_to_move := false

func _ready() -> void:
	walk_speed = randf_range(walk_speed_range.x, walk_speed_range.y)
	model.scale = Vector3.ONE * randf_range(0.9, 1.1)
	_contagion_timer = randf() * 0.25  # dessincroniza checagens de contágio

	if not walk_anims.is_empty():
		_walk_anim = walk_anims.pick_random()
	if not _has_anim(_walk_anim):
		_walk_anim = &"Walk"

	nav.max_speed = flee_speed
	nav.velocity_computed.connect(_on_velocity_computed)

	_current_idle_anim = idle_anim
	if _has_anim(idle_anim):
		anim.play(idle_anim)
		anim.seek(randf() * anim.current_animation_length, true)

	_create_indicator()
	idle_timer = 9999.0  # congelado até o nav sincronizar
	_deferred_start()

func _deferred_start() -> void:
	await get_tree().physics_frame # 3 frames p/ o NavigationAgent3D registrar a posição real do corpo
	await get_tree().physics_frame
	await get_tree().physics_frame
	nav.target_position = global_position
	await get_tree().physics_frame
	_ready_to_move = true
	idle_timer = randf_range(1.0, 3.0)

func _physics_process(delta: float) -> void:
	if not _ready_to_move:
		velocity = Vector3.ZERO
		return
	fear = maxf(fear - fear_decay * delta, 0.0)
	_contagion_timer -= delta
	if _contagion_timer <= 0.0:
		_contagion_timer = 0.25
		_check_contagion(0.25)
	var desired := Vector3.ZERO

	match state:
		State.IDLE, State.TALK:
			idle_timer -= delta
			if idle_timer <= 0.0:
				_after_idle()
		State.ACTIVITY:
			_activity_timer -= delta
			if _activity_timer <= 0.0:
				_leave_activity()
		State.WALK:
			_update_walk_state(delta)
			if state == State.WALK:
				desired = _path_velocity(walk_speed)
		State.FOLLOW:
			desired = _follow_velocity(delta)
		State.FLEE:
			if nav.is_navigation_finished():
				fear = minf(fear, 0.2)
				_after_flee()
			else:
				desired = _path_velocity(flee_speed * (0.6 + 0.4 * fear))

	if nav.avoidance_enabled:
		nav.velocity = desired            # resultado chega em velocity_computed
	else:
		_on_velocity_computed(desired)    # sem avoidance: usa velocidade desejada

func _on_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	move_and_slide()
	_update_facing(get_physics_process_delta_time())
	_update_animation()

# ---------- Movimento ----------

func _path_velocity(speed: float) -> Vector3:
	if nav.is_navigation_finished():
		return Vector3.ZERO
	var dir := nav.get_next_path_position() - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		return Vector3.ZERO
	return dir.normalized() * speed

func _follow_velocity(delta: float) -> Vector3:
	if not is_instance_valid(leader):
		leader = null
		_enter_idle()
		return Vector3.ZERO
	_follow_timer -= delta
	if _follow_timer <= 0.0:
		_follow_timer = 0.4
		var slot := leader.global_position + follow_offset
		nav.target_position = NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), slot)
	if nav.is_navigation_finished():
		return Vector3.ZERO
	var dist := global_position.distance_to(nav.target_position)
	var speed := clampf(dist * 1.5, 0.0, walk_speed * follow_max_speed_factor)
	var dir := nav.get_next_path_position() - global_position
	dir.y = 0.0
	return dir.normalized() * speed

# ---------- Máquina de estados ----------

func _enter_idle() -> void:
	_release_pending_spot()
	idle_timer = randf_range(idle_time_range.x, idle_time_range.y)
	_talk_partner = _find_partner()
	if _talk_partner != null and _has_anim(talk_anim) and randf() < talk_chance:
		state = State.TALK
		return
	_talk_partner = null
	_current_idle_anim = _pick_idle_anim()
	state = State.IDLE

func _enter_follow() -> void:
	_release_pending_spot()
	_follow_timer = 0.0
	state = State.FOLLOW

func _leave_activity() -> void:
	if _activity_spot != null:
		_activity_spot.release(self)
		_activity_spot = null
	_activity_look_dir = Vector3.ZERO
	_enter_idle()

func _after_idle() -> void:
	if is_instance_valid(leader):
		_enter_follow()
		return
	if is_leader and _followers_far(): # Líderes esperam o grupo se algum seguidor estiver longe demais
		idle_timer = randf_range(1.5, 3.0)
		_current_idle_anim = _pick_idle_anim()
		state = State.IDLE
		return
	_pick_new_destination()

func _followers_far() -> bool:
	for node in get_tree().get_nodes_in_group("crowd"):
		var other := node as CrowdAgentNew
		if other != null and other.leader == self:
			if global_position.distance_to(other.global_position) > leader_wait_radius:
				return true
	return false

func _after_flee() -> void:
	if is_instance_valid(leader):
		_enter_follow()
	else:
		_enter_idle()

func _pick_new_destination() -> void:
	if randf() < activity_spot_seek_chance:
		var spot := _find_activity_spot()
		if spot != null:
			_target_activity_spot = spot
			nav.target_position = NavigationServer3D.map_get_closest_point(
				nav.get_navigation_map(),
				spot.global_position + Vector3(
					randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5)
				)
			)
			_walk_stall_timer = 0.0
			_walk_timeout = 0.0
			state = State.WALK
			return
	_target_activity_spot = null
	var target_pos: Vector3
	var waypoints := get_tree().get_nodes_in_group("waypoints")
	if waypoints.is_empty():
		target_pos = NavigationServer3D.map_get_random_point(nav.get_navigation_map(), 1, true)
	else:
		var wp := waypoints.pick_random() as Node3D
		target_pos = wp.global_position + Vector3(
			randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0)
		)
	nav.target_position = NavigationServer3D.map_get_closest_point(
		nav.get_navigation_map(), target_pos
	)
	_walk_stall_timer = 0.0
	_walk_timeout = 0.0
	state = State.WALK

func _find_activity_spot() -> ActivitySpot:
	var candidates: Array[ActivitySpot] = []
	for node in get_tree().get_nodes_in_group("activity_spots"):
		var spot := node as ActivitySpot
		if spot != null and spot.is_available() and _has_anim(spot.animation):
			candidates.append(spot)
	return candidates.pick_random() if not candidates.is_empty() else null

# ---------- Pânico ----------

func panic(danger_pos: Vector3) -> void:
	if global_position.distance_to(danger_pos) > alarm_radius:
		return
	fear = 1.0
	_flee_from(danger_pos)

func _flee_from(danger_pos: Vector3) -> void:
	_release_pending_spot()
	var away := global_position - danger_pos
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.RIGHT
	var dest := global_position + away.normalized() * 12.0
	nav.target_position = NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), dest)
	state = State.FLEE

func _check_contagion(step: float) -> void:
	var infected := 0
	var center := Vector3.ZERO
	for node in get_tree().get_nodes_in_group("crowd"):
		var other := node as CrowdAgentNew
		if other == null or other == self:
			continue
		if other.state == State.FLEE and global_position.distance_to(other.global_position) <= contagion_radius:
			infected += 1
			center += other.global_position
	if infected == 0:
		return
	fear = minf(fear + contagion_rate * infected * step, 1.0)
	if state != State.FLEE and fear >= panic_threshold:
		_flee_from(center / infected)

func _find_partner() -> CrowdAgentNew:
	var best: CrowdAgentNew = null
	var best_dist := talk_distance
	for node in get_tree().get_nodes_in_group("crowd"):
		var other := node as CrowdAgentNew
		if other == null or other == self:
			continue
		# só conversa com quem está parado
		if Vector2(other.velocity.x, other.velocity.z).length_squared() > 0.04:
			continue
		var d := global_position.distance_to(other.global_position)
		if d < best_dist:
			best_dist = d
			best = other
	return best

# ---------- API pública ----------

func make_leader() -> void:
	is_leader = true
	if _indicator:
		_indicator.scale = Vector3(1.6, 1.0, 1.6)

func join_group(new_leader: CrowdAgentNew) -> void:
	leader = new_leader
	var angle := randf() * TAU
	var radius := randf_range(follow_radius_range.x, follow_radius_range.y)
	follow_offset = Vector3(cos(angle), 0.0, sin(angle)) * radius
	_enter_follow()

func set_avoidance(enabled: bool) -> void:
	nav.avoidance_enabled = enabled

func set_indicator_visible(visible_flag: bool) -> void:
	if _indicator != null:
		_indicator.visible = visible_flag

func _exit_tree() -> void:
	if is_instance_valid(_activity_spot):
		_activity_spot.release(self)
	if is_instance_valid(_target_activity_spot):
		_target_activity_spot.release(self)

# ---------- Orientação e animação ----------

func _update_facing(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var look := Vector3.ZERO
	if flat.length() > 0.15:
		look = flat
	elif state == State.ACTIVITY and _activity_look_dir != Vector3.ZERO:
		look = _activity_look_dir
	elif state == State.TALK and is_instance_valid(_talk_partner):
		look = _talk_partner.global_position - global_position
		look.y = 0.0
	if look.length() > 0.1:
		var target_yaw := atan2(look.x, look.z) + model_yaw_offset
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_speed * delta)

func _update_animation() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.15:
		_play(_standing_anim(), 1.0)
	elif state == State.FLEE:
		_play(run_anim, clampf(speed / run_anim_ref_speed, 0.6, 1.6))
	else:
		_play(_walk_anim, clampf(speed / walk_anim_ref_speed, 0.6, 1.8))

func _standing_anim() -> StringName:
	if state == State.ACTIVITY:
		return _current_activity
	if state == State.TALK and _has_anim(talk_anim):
		return talk_anim
	# Seguidor parado também conversa quando o líder está conversando
	if state == State.FOLLOW and is_instance_valid(leader) and leader.state == State.TALK and _has_anim(talk_anim):
		return talk_anim
	return _current_idle_anim

func _pick_idle_anim() -> StringName:
	var options: Array[StringName] = []
	if _has_anim(idle_anim):
		options.append(idle_anim)
	for variant in idle_variants:
		if _has_anim(variant):
			options.append(variant)
	if options.is_empty():
		return idle_anim
	return options.pick_random()

func _play(anim_name: StringName, speed_scale: float) -> void:
	if not _has_anim(anim_name):
		return
	if anim.current_animation != anim_name:
		anim.play(anim_name, 0.25)  # 0.25s de blend entre clipes
	anim.speed_scale = speed_scale

func _has_anim(anim_name: StringName) -> bool:
	return anim != null and anim_name != &"" and anim.has_animation(anim_name)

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
	_indicator.position.y = 0.03
	_indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_indicator)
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

# ---------- Caminhada ----------

func _update_walk_state(delta: float) -> void:
	_walk_timeout += delta
	if _walk_timeout > 15.0:
		# Travado andando -> desiste do destino atual
		_walk_timeout = 0.0
		_release_pending_spot()
		_enter_idle()
		return
	if not nav.is_navigation_finished():
		_walk_stall_timer = 0.0
		return
	if global_position.distance_to(nav.target_position) < 1.5:
		_walk_stall_timer = 0.0
		_on_walk_arrived()
		return
	_walk_stall_timer += delta
	if _walk_stall_timer >= 1.0:
		_walk_stall_timer = 0.0
		_on_walk_arrived()

func _on_walk_arrived() -> void:
	if is_instance_valid(_target_activity_spot):
		var spot := _target_activity_spot
		_target_activity_spot = null
		# Se por qualquer motivo não esta perto do spot, descarta
		if global_position.distance_to(spot.global_position) > 3.0:
			spot.release(self)
			_enter_idle()
			return
		_enter_activity_at_spot(spot)
	else:
		_enter_idle()

func _enter_activity_at_spot(spot: ActivitySpot) -> void:
	if not spot.is_available() or not _has_anim(spot.animation):
		_enter_idle()
		return
	spot.reserve(self)
	_activity_spot = spot
	_current_activity = spot.animation
	_activity_timer = randf_range(spot.duration_range.x, spot.duration_range.y)
	_activity_look_dir = (spot.global_transform.basis * spot.look_direction).normalized()
	anim.play(_current_activity)
	state = State.ACTIVITY

func _release_pending_spot() -> void:
	if is_instance_valid(_target_activity_spot):
		_target_activity_spot.release(self)
		_target_activity_spot = null
	if is_instance_valid(_activity_spot):
		_activity_spot.release(self)
		_activity_spot = null
	_activity_look_dir = Vector3.ZERO
