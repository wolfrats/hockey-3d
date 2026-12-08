class_name IceSpray3D
extends MultiMeshInstance3D

const MAX_PARTICLES: int = 96
const LIFETIME: float = 0.45
const PARTICLE_SIZE: float = 0.08

static var _shared_mat: StandardMaterial3D = null

var _positions: PackedVector3Array = PackedVector3Array()
var _velocities: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _active_count: int = 0
var _warmup_frames: int = 2


static func _get_shared_material() -> StandardMaterial3D:
	if _shared_mat == null:
		_shared_mat = StandardMaterial3D.new()
		_shared_mat.albedo_color = Color(0.92, 0.97, 1.0, 0.85)
		_shared_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_mat.roughness = 0.2
	return _shared_mat


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-40.0, -2.0, -25.0), Vector3(80.0, 20.0, 50.0))
	material_override = _get_shared_material()

	_positions.resize(MAX_PARTICLES)
	_velocities.resize(MAX_PARTICLES)
	_ages.resize(MAX_PARTICLES)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Globals.get_unit_box_mesh()
	mm.instance_count = MAX_PARTICLES
	# Pre-warm GPU shader/pipeline at scene start with a single sub-pixel instance
	mm.visible_instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, 0.05, 0.0)))
	multimesh = mm
	_warmup_frames = 2


func setup(origin: Vector3, direction: Vector3, count: int = 12, speed: float = 4.0) -> void:
	emit_burst(origin, direction, count, speed)


func emit_burst(origin: Vector3, direction: Vector3, count: int = 12, speed: float = 4.0) -> void:
	if multimesh == null:
		return
	var spray_dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	var base_basis := Basis.from_scale(Vector3.ONE * PARTICLE_SIZE)

	for _i in range(count):
		var idx: int
		if _active_count < MAX_PARTICLES:
			idx = _active_count
			_active_count += 1
		else:
			# Pool is full: reuse the oldest particle slot
			idx = 0
			var max_age: float = _ages[0]
			for j in range(1, MAX_PARTICLES):
				if _ages[j] > max_age:
					max_age = _ages[j]
					idx = j

		var jitter := Vector3(randf_range(-0.65, 0.65), randf_range(0.35, 1.15), randf_range(-0.65, 0.65))
		var vel: Vector3 = (spray_dir * 0.7 + jitter).normalized() * randf_range(speed * 0.5, speed * 1.15)
		_positions[idx] = origin
		_velocities[idx] = vel
		_ages[idx] = 0.0
		multimesh.set_instance_transform(idx, Transform3D(base_basis, origin))

	multimesh.visible_instance_count = _active_count


func _process(delta: float) -> void:
	if _warmup_frames > 0:
		_warmup_frames -= 1
		if _warmup_frames == 0 and _active_count == 0 and multimesh != null:
			multimesh.visible_instance_count = 0

	if _active_count == 0 or multimesh == null:
		return

	var i: int = _active_count - 1
	while i >= 0:
		var next_age: float = _ages[i] + delta
		if next_age >= LIFETIME:
			_active_count -= 1
			if i < _active_count:
				_positions[i] = _positions[_active_count]
				_velocities[i] = _velocities[_active_count]
				_ages[i] = _ages[_active_count]
				var moved_sz: float = maxf(0.001, (1.0 - (_ages[i] / LIFETIME)) * PARTICLE_SIZE)
				multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * moved_sz), _positions[i]))
			i -= 1
			continue

		_ages[i] = next_age
		var v: Vector3 = _velocities[i]
		v.y -= 9.8 * delta
		var p: Vector3 = _positions[i] + v * delta
		if p.y < 0.02:
			p.y = 0.02
			v.y = 0.0
		_positions[i] = p
		_velocities[i] = v

		var sz: float = maxf(0.001, (1.0 - (next_age / LIFETIME)) * PARTICLE_SIZE)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), p))
		i -= 1

	multimesh.visible_instance_count = _active_count
