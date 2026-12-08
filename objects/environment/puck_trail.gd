class_name PuckTrail3D
extends MultiMeshInstance3D

const MAX_POINTS: int = 24
const MAX_SEGMENTS: int = MAX_POINTS - 1
const TRAIL_HALF_WIDTH: float = 0.10
const MIN_TRAIL_SPEED: float = 5.0
const MAX_TRAIL_SPEED: float = 16.5
const POINT_LIFETIME: float = 0.34

static var _shared_mesh: PlaneMesh = null
static var _shared_mat: StandardMaterial3D = null

var _positions: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _warmup_frames: int = 2
var _last_visible_count: int = 1


static func _get_shared_mesh() -> PlaneMesh:
	if _shared_mesh == null:
		_shared_mesh = PlaneMesh.new()
		_shared_mesh.size = Vector2(1.0, 1.0)
		_shared_mesh.subdivide_width = 0
		_shared_mesh.subdivide_depth = 0
	return _shared_mesh


static func _get_shared_material() -> StandardMaterial3D:
	if _shared_mat == null:
		_shared_mat = StandardMaterial3D.new()
		_shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_mat.vertex_color_use_as_albedo = true
		_shared_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shared_mat.no_depth_test = false
	return _shared_mat


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-40.0, -2.0, -25.0), Vector3(80.0, 20.0, 50.0))
	material_override = _get_shared_material()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _get_shared_mesh()
	mm.instance_count = MAX_SEGMENTS
	# Render 1 sub-pixel zero-alpha instance during the first two ticks so the GPU compiles
	# and caches the pipeline at scene load instead of hitching on the first stick hit.
	mm.visible_instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, 0.05, 0.0)))
	mm.set_instance_color(0, Color(1.0, 1.0, 1.0, 0.0))
	multimesh = mm
	_warmup_frames = 2
	_last_visible_count = 1


func clear() -> void:
	_positions.clear()
	_ages.clear()
	_speeds.clear()
	if multimesh != null and _warmup_frames <= 0 and _last_visible_count != 0:
		multimesh.visible_instance_count = 0
		_last_visible_count = 0


func step_trail(delta: float, world_pos: Vector3, vel: Vector3, is_visible: bool) -> void:
	if _warmup_frames > 0:
		_warmup_frames -= 1

	if not is_visible:
		clear()
		return

	var write_idx: int = 0
	var count: int = _positions.size()
	for i in range(count):
		var next_age: float = _ages[i] + delta
		if next_age < POINT_LIFETIME:
			if write_idx != i:
				_positions[write_idx] = _positions[i]
				_ages[write_idx] = next_age
				_speeds[write_idx] = _speeds[i]
			else:
				_ages[write_idx] = next_age
			write_idx += 1
	if write_idx < count:
		_positions.resize(write_idx)
		_ages.resize(write_idx)
		_speeds.resize(write_idx)

	var speed: float = vel.length()
	if speed >= MIN_TRAIL_SPEED:
		var cur_size: int = _positions.size()
		var should_add: bool = cur_size == 0 or _positions[cur_size - 1].distance_squared_to(world_pos) > 0.0196
		if should_add:
			if cur_size >= MAX_POINTS:
				for i in range(1, cur_size):
					_positions[i - 1] = _positions[i]
					_ages[i - 1] = _ages[i]
					_speeds[i - 1] = _speeds[i]
				_positions[cur_size - 1] = world_pos
				_ages[cur_size - 1] = 0.0
				_speeds[cur_size - 1] = speed
			else:
				_positions.append(world_pos)
				_ages.append(0.0)
				_speeds.append(speed)

	_update_multimesh()


func _update_multimesh() -> void:
	if multimesh == null:
		return

	var pt_count: int = _positions.size()
	if pt_count < 2:
		if _warmup_frames <= 0 and _last_visible_count != 0:
			multimesh.visible_instance_count = 0
			_last_visible_count = 0
		return

	var written: int = 0
	for i in range(pt_count - 1):
		var p0: Vector3 = _positions[i]
		var p1: Vector3 = _positions[i + 1]
		var a := Vector3(p0.x, maxf(0.03, p0.y), p0.z)
		var b := Vector3(p1.x, maxf(0.03, p1.y), p1.z)
		var diff: Vector3 = b - a
		var seg_len: float = diff.length()
		if seg_len < 0.001:
			continue

		var fwd: Vector3 = diff / seg_len
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT
		else:
			side = side.normalized()
		var up: Vector3 = fwd.cross(side).normalized()
		if up.y < 0.0:
			up = -up

		var age: float = (_ages[i] + _ages[i + 1]) * 0.5
		var speed: float = (_speeds[i] + _speeds[i + 1]) * 0.5
		var life_t: float = clampf(1.0 - age / POINT_LIFETIME, 0.0, 1.0)
		var speed_t: float = clampf((speed - MIN_TRAIL_SPEED) / (MAX_TRAIL_SPEED - MIN_TRAIL_SPEED), 0.0, 1.0)
		var width: float = maxf(0.005, TRAIL_HALF_WIDTH * 2.0 * life_t * (0.5 + 0.7 * speed_t))

		var base_col: Color = Color(0.45, 0.85, 1.0).lerp(Color(1.0, 0.55, 0.12), speed_t)
		if speed_t > 0.75:
			base_col = base_col.lerp(Color(1.0, 0.18, 0.08), (speed_t - 0.75) * 4.0)
		base_col.a = life_t * (0.28 + 0.52 * speed_t)

		var basis := Basis(side * width, up, fwd * (seg_len + 0.025))
		var mid: Vector3 = (a + b) * 0.5
		multimesh.set_instance_transform(written, Transform3D(basis, mid))
		multimesh.set_instance_color(written, base_col)
		written += 1

	multimesh.visible_instance_count = written
	_last_visible_count = written
