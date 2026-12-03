class_name ActivitySpot
extends Marker3D

@export var animation: StringName = &"Fixing_Kneeling"
@export var duration_range := Vector2(3.0, 6.0)
@export var look_direction := Vector3.FORWARD

@export_group("Visual")
@export var available_color := Color(0.15, 0.85, 1.0, 0.9)
@export var busy_color := Color(0.45, 0.45, 0.45, 0.5)
@export var aura_radius := 0.9

var occupant: Node = null
var _aura_mat: StandardMaterial3D

func _ready() -> void:
	add_to_group("activity_spots")
	_create_aura()

func _process(_delta: float) -> void:
	var active := _is_occupied()
	if not active:
		occupant = null
	_aura_mat.albedo_color = busy_color if active else available_color

func is_available() -> bool:
	return not is_instance_valid(occupant)

func reserve(who: Node) -> void:
	occupant = who

func release(who: Node) -> void:
	if occupant == who:
		occupant = null

func _is_occupied() -> bool:
	if not is_instance_valid(occupant) or not occupant is CrowdAgentNew:
		return false
	var agent := occupant as CrowdAgentNew
	return agent.state == CrowdAgentNew.State.ACTIVITY and agent._activity_spot == self

func _create_aura() -> void:
	var aura := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = aura_radius
	disc.bottom_radius = aura_radius
	disc.height = 0.02
	disc.radial_segments = 32
	disc.rings = 1
	aura.mesh = disc
	aura.position.y = 0.02
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura_mat = StandardMaterial3D.new()
	_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aura_mat.albedo_color = available_color
	aura.material_override = _aura_mat
	add_child(aura)
