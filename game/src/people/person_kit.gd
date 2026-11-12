class_name PersonKit
extends RefCounted
## People until the real models come (docs/10-model-sorovi.md): one
## low-poly body per kind, built here, animated by person.gdshader (bones
## and colour slots in UV2, the look and the motion per instance), so a
## crowd costs one draw.
##
##   var mesh := PersonKit.mesh("woman")
##   var look := PersonKit.look(rng, "woman")         # Vector2 (x, y data)
##   mm.set_instance_custom_data(i, Color(look.x, look.y, phase, PersonKit.WALK))
##   mi.material_override = PersonKit.single(look, PersonKit.SIGNAL)  # one person

enum { IDLE, WALK, TALK, SIGNAL, WAVE, RUN }
const KINDS := ["man", "woman", "inspector", "elder"]
const SHADER := preload("res://assets/shaders/person.gdshader")

enum Bone { PELVIS, TORSO, HEAD, UARM_L, FARM_L, UARM_R, FARM_R, THIGH_L, SHIN_L, THIGH_R, SHIN_R }
enum Slot { SKIN, TOP, BOTTOM, SHOES, HAIR, HAT, VEST, DRESS }

static var _meshes := {}
static var _mm_material: ShaderMaterial


static func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var woman := kind == "woman"
	var inspector := kind == "inspector"
	# Legs and feet.
	for side: float in [-1.0, 1.0]:
		var x := 0.095 * side
		var thigh := Bone.THIGH_L if side < 0.0 else Bone.THIGH_R
		var shin := Bone.SHIN_L if side < 0.0 else Bone.SHIN_R
		_prism(st, Vector3(x, 0.0, -0.035), 0.0, 0.075, 0.1, 0.1, 0.25, 0.22, shin, Slot.SHOES)
		_prism(st, Vector3(x, 0.0, 0.0), 0.07, 0.5, 0.105, 0.125, 0.11, 0.13, shin, Slot.BOTTOM)
		_prism(st, Vector3(x, 0.0, 0.0), 0.48, 0.95, 0.13, 0.165, 0.14, 0.17, thigh, Slot.BOTTOM)
	# Hips and body.
	_prism(st, Vector3.ZERO, 0.86, 1.02, 0.34, 0.35, 0.2, 0.21, Bone.PELVIS, Slot.BOTTOM)
	var waist := 0.32 if woman else 0.34
	_prism(st, Vector3.ZERO, 1.0, 1.47, waist, 0.42, 0.2, 0.22, Bone.TORSO, Slot.TOP)
	if inspector:
		# The reflective vest over the tunic.
		_prism(st, Vector3.ZERO, 1.04, 1.44, waist + 0.025, 0.44, 0.225, 0.245, Bone.TORSO, Slot.VEST)
	if woman:
		# A long dress of atlas silk from the waist to below the knee.
		_cone(st, 1.04, 0.32, 0.17, 0.27, Bone.PELVIS, Slot.DRESS)
	# Neck and head.
	_prism(st, Vector3.ZERO, 1.46, 1.56, 0.1, 0.1, 0.1, 0.1, Bone.HEAD, Slot.SKIN)
	_sphere(st, Vector3(0, 1.655, -0.005), Vector3(0.105, 0.125, 0.115), Bone.HEAD, Slot.SKIN, 0.0)
	# Hair: the top and back of the head.
	_sphere(st, Vector3(0, 1.675, 0.012), Vector3(0.112, 0.118, 0.118), Bone.HEAD, Slot.HAIR, 0.3)
	# The hat slot: a do'ppi (a low square cap), the service's peaked cap, or
	# a headscarf over the head and shoulders.
	if inspector:
		_prism(st, Vector3(0, 0, 0.01), 1.73, 1.79, 0.235, 0.27, 0.26, 0.29, Bone.HEAD, Slot.HAT)
		_prism(st, Vector3(0, 0, -0.13), 1.735, 1.75, 0.2, 0.2, 0.08, 0.08, Bone.HEAD, Slot.SHOES)
	elif woman:
		_sphere(st, Vector3(0, 1.665, 0.01), Vector3(0.13, 0.142, 0.135), Bone.HEAD, Slot.HAT, -0.25)
	else:
		_prism(st, Vector3(0, 0, 0.0), 1.735, 1.8, 0.2, 0.19, 0.2, 0.19, Bone.HEAD, Slot.HAT)
	# Arms: sleeves, then hands.
	for side: float in [-1.0, 1.0]:
		var x := 0.235 * side
		var up := Bone.UARM_L if side < 0.0 else Bone.UARM_R
		var fore := Bone.FARM_L if side < 0.0 else Bone.FARM_R
		_prism(st, Vector3(x, 0, 0), 1.11, 1.46, 0.095, 0.105, 0.1, 0.11, up, Slot.TOP)
		_prism(st, Vector3(x, 0, 0), 0.87, 1.14, 0.08, 0.09, 0.085, 0.095, fore, Slot.TOP)
		_prism(st, Vector3(x, 0, 0), 0.76, 0.88, 0.07, 0.075, 0.035, 0.045, fore, Slot.SKIN)
	if inspector:
		# The baton (jezl): striped... drawn white, in the right hand.
		_prism(st, Vector3(0.235, 0, -0.04), 0.5, 0.82, 0.03, 0.03, 0.03, 0.03, Bone.FARM_R, Slot.VEST)
	st.index()
	var m := st.commit()
	_meshes[kind] = m
	return m


## The shared material of crowds (MultiMesh with custom data).
static func crowd_material() -> ShaderMaterial:
	if _mm_material == null:
		_mm_material = ShaderMaterial.new()
		_mm_material.shader = SHADER
		_mm_material.set_shader_parameter("multimesh", true)
		ShaderWarmup.register(_mm_material)
	return _mm_material


## A material of its own for one person (the player, the stopped driver).
static func single(look: Vector2, anim: int, phase := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("multimesh", false)
	m.set_shader_parameter("person", Vector4(look.x, look.y, phase, anim))
	return m


static func set_anim(m: ShaderMaterial, anim: int) -> void:
	var p: Vector4 = m.get_shader_parameter("person")
	if int(p.w) != anim:
		m.set_shader_parameter("person", Vector4(p.x, p.y, p.z, anim))


## A random look for a kind: Vector2(x, y) of the shader's packing.
static func look(rng: RandomNumberGenerator, kind: String) -> Vector2:
	var top := rng.randi() % 16
	var bottom := rng.randi() % 8
	var skin := rng.randi() % 4
	var hair := 0 if rng.randf() < 0.75 else 1
	var hat := 0
	var hat_on := 0
	match kind:
		"inspector":
			top = 14 # the tunic's dark blue-grey
			bottom = 7
			hat = 1
			hat_on = 1
		"woman":
			hat = 2 + rng.randi() % 6
			hat_on = 1 if rng.randf() < 0.7 else 0
		"elder":
			hair = 2 + rng.randi() % 2
			hat = 0
			hat_on = 1 if rng.randf() < 0.8 else 0
			top = [3, 4, 13, 15, 2][rng.randi() % 5]
		_:
			hat_on = 1 if rng.randf() < 0.18 else 0
	return Vector2(top + 16 * bottom + 256 * skin, hair + 16 * hat + 256 * hat_on)


# ------------------------------------------------------------------ geometry
static func _v(st: SurfaceTool, p: Vector3, n: Vector3, bone: int, slot: int) -> void:
	st.set_normal(n)
	st.set_uv2(Vector2(bone, slot))
	st.add_vertex(p)


## A triangle facing `n` (Godot's front faces wind clockwise, as MeshUtil.tri).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		bone: int, slot: int) -> void:
	var face := na + nb + nc
	if (b - a).cross(c - a).dot(face) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	_v(st, a, na, bone, slot)
	_v(st, b, nb, bone, slot)
	_v(st, c, nc, bone, slot)


## A flat quad facing away from `centre`.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, centre: Vector3, bone: int,
		slot: int) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c + d) * 0.25 - centre) < 0.0:
		n = -n
	_tri(st, a, b, c, n, n, n, bone, slot)
	_tri(st, a, c, d, n, n, n, bone, slot)


## A box tapering from (w0, d0) at y0 to (w1, d1) at y1 round centre c (x, z).
static func _prism(st: SurfaceTool, c: Vector3, y0: float, y1: float, w0: float, w1: float, d0: float, d1: float,
		bone: int, slot: int) -> void:
	var b := [Vector3(c.x - w0 * 0.5, y0, c.z - d0 * 0.5), Vector3(c.x + w0 * 0.5, y0, c.z - d0 * 0.5),
			Vector3(c.x + w0 * 0.5, y0, c.z + d0 * 0.5), Vector3(c.x - w0 * 0.5, y0, c.z + d0 * 0.5)]
	var t := [Vector3(c.x - w1 * 0.5, y1, c.z - d1 * 0.5), Vector3(c.x + w1 * 0.5, y1, c.z - d1 * 0.5),
			Vector3(c.x + w1 * 0.5, y1, c.z + d1 * 0.5), Vector3(c.x - w1 * 0.5, y1, c.z + d1 * 0.5)]
	var ctr := Vector3(c.x, (y0 + y1) * 0.5, c.z)
	for i in 4:
		var j := (i + 1) % 4
		_quad(st, b[i], b[j], t[j], t[i], ctr, bone, slot)
	_quad(st, t[0], t[1], t[2], t[3], ctr, bone, slot)
	_quad(st, b[3], b[2], b[1], b[0], ctr, bone, slot)


## An ellipsoid (radii r) round c; `cut` > 0 keeps only its top above
## cut * r.y (hair), < 0 keeps it down to that (a scarf over the shoulders).
static func _sphere(st: SurfaceTool, c: Vector3, r: Vector3, bone: int, slot: int, cut: float) -> void:
	var lon := 10
	var lat := 7
	for i in lat:
		for j in lon:
			var corners: Array[Vector3] = []
			for k in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var th := PI * float(k[0]) / lat
				var ph := TAU * float(k[1]) / lon
				corners.append(Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)))
			var mid_y := (corners[0].y + corners[2].y) * 0.5
			if cut > 0.0 and mid_y < cut:
				continue
			if cut < 0.0 and mid_y < cut:
				continue
			# Hair leaves the face open (front, lower half).
			var mid_z := (corners[0].z + corners[2].z) * 0.5
			if slot == Slot.HAIR and mid_z < -0.35 and mid_y < 0.75:
				continue
			if slot == Slot.HAT and cut < 0.0 and mid_z < -0.45 and mid_y < 0.6 and mid_y > -0.2:
				continue # the scarf frames the face
			var p: Array[Vector3] = []
			for q in corners:
				p.append(c + q * r)
			# Outward normals (per corner).
			var nn: Array[Vector3] = []
			for q in corners:
				nn.append((q / r).normalized())
			_tri(st, p[0], p[1], p[2], nn[0], nn[1], nn[2], bone, slot)
			_tri(st, p[0], p[2], p[3], nn[0], nn[2], nn[3], bone, slot)


## A cone (the dress) from radius r_top at y_top down to r_bottom at y_bottom.
static func _cone(st: SurfaceTool, y_top: float, y_bottom: float, r_top: float, r_bottom: float, bone: int,
		slot: int) -> void:
	var seg := 10
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var t0 := Vector3(cos(a0) * r_top, y_top, sin(a0) * r_top * 0.75)
		var t1 := Vector3(cos(a1) * r_top, y_top, sin(a1) * r_top * 0.75)
		var b0 := Vector3(cos(a0) * r_bottom, y_bottom, sin(a0) * r_bottom * 0.8)
		var b1 := Vector3(cos(a1) * r_bottom, y_bottom, sin(a1) * r_bottom * 0.8)
		var n0 := Vector3(cos(a0), 0.25, sin(a0)).normalized()
		var n1 := Vector3(cos(a1), 0.25, sin(a1)).normalized()
		_tri(st, t0, b1, b0, n0, n1, n0, bone, slot)
		_tri(st, t0, t1, b1, n0, n1, n1, bone, slot)
