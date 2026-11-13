class_name CarMerge
extends RefCounted
## Fewer draws for a car model: its parts that never move against the body
## become one mesh per layer, and every "plain" surface (an opaque PBR
## material with no texture, emission or clear coat: trim, chrome, rubber,
## cabin plastics...) of those parts becomes one surface whose colour,
## metallic and roughness ride in the vertices (car_merged shader below:
## the same lighting as StandardMaterial3D). The rest (paint, glass, the
## plates, the tail lenses that light up) is merged by material: one surface
## per material. Moving parts (a wheel, the steering wheel) keep their own
## node; their surfaces are merged in place.
##
## A part stays as it is when `keep` says so (lamps, gauges...) or when it
## has a material_override; the caller lists what must stay separate.

## The merged shader, by variant: cull back / receives no shadows (the
## cabin, Car._cabin) / both sides.
const _CODE := """shader_type spatial;
render_mode %s;
void fragment() {
	// The colour as StandardMaterial3D's albedo_color has it (sRGB, 8 bits a
	// channel: dark trim keeps its value); its source_color conversion is
	// done here where the renderer makes one (not on OpenGL).
	vec3 c = COLOR.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = c;
#else
	ALBEDO = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
#endif
	METALLIC = UV2.x;
	ROUGHNESS = UV2.y;
}
"""

static var _mats := {}
static var _cache := {} # signature -> ArrayMesh


## Whether the merged shader reproduces `m` from per-vertex values.
static func is_plain(m: Material) -> bool:
	var sm := m as StandardMaterial3D
	if sm == null or sm.next_pass != null or sm.render_priority != 0:
		return false
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled or sm.clearcoat_enabled \
			or sm.normal_enabled or sm.rim_enabled or sm.anisotropy_enabled or sm.ao_enabled \
			or sm.heightmap_enabled or sm.subsurf_scatter_enabled or sm.backlight_enabled \
			or sm.refraction_enabled or sm.detail_enabled or sm.vertex_color_use_as_albedo:
		return false
	if sm.albedo_texture or sm.metallic_texture or sm.roughness_texture:
		return false
	if sm.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			or sm.diffuse_mode != BaseMaterial3D.DIFFUSE_BURLEY \
			or sm.specular_mode != BaseMaterial3D.SPECULAR_SCHLICK_GGX \
			or sm.cull_mode == BaseMaterial3D.CULL_FRONT or sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
			or sm.grow or sm.use_point_size or sm.fixed_size or sm.no_depth_test or sm.disable_ambient_light \
			or sm.disable_fog or sm.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED \
			or sm.proximity_fade_enabled or sm.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY \
			or sm.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	return is_equal_approx(sm.metallic_specular, 0.5)


## The merged shader's material for a plain material's variant.
static func material_for(m: StandardMaterial3D) -> ShaderMaterial:
	var key := ("ns" if m.disable_receive_shadows else "s") + ("2" if m.cull_mode == BaseMaterial3D.CULL_DISABLED else "")
	if _mats.has(key):
		return _mats[key]
	var modes := ["cull_disabled" if key.ends_with("2") else "cull_back"]
	if m.disable_receive_shadows:
		modes.append("shadows_disabled")
	var sh := Shader.new()
	sh.code = _CODE % ", ".join(modes)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_mats[key] = sm
	return sm


static func _variant(m: StandardMaterial3D) -> String:
	return ("ns" if m.disable_receive_shadows else "s") + ("2" if m.cull_mode == BaseMaterial3D.CULL_DISABLED else "")


static func _active(mi: GeometryInstance3D, mesh: Mesh, s: int) -> Material:
	var o := (mi as MeshInstance3D).get_surface_override_material(s) if mi is MeshInstance3D else null
	return o if o else mesh.surface_get_material(s)


static func _transparent(m: Material) -> bool:
	var bm := m as BaseMaterial3D
	return bm != null and bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


## Builds a mesh from buckets: each bucket = {"plain": variant or "",
## "parts": [[mesh, surface, xform, material]]}; returns the mesh (surface
## i = bucket i).
static func _build(buckets: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for b: Dictionary in buckets:
		var parts: Array = b["parts"]
		var first_mat: Material = null
		if b["plain"] == "":
			first_mat = (parts[0][0] as Mesh).surface_get_material(parts[0][1])
		var arrays := _concat(parts, b["plain"] != "")
		if arrays.is_empty():
			# (A material that needs the tangents: the slower general way.)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p: Array in parts:
				st.append_from(p[0], p[1], p[2])
			st.commit(out)
		else:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# The imported material (its name tells the role: "lamp_red"...).
		out.surface_set_material(out.get_surface_count() - 1, first_mat)
	return out


## The parts' triangles in one set of arrays (positions and normals in the
## merged space, UVs when every part has them; for a plain surface each
## part's colour, metallic and roughness in COLOR and UV2). Empty when a
## part's material needs tangents (a normal map).
static func _concat(parts: Array, plain: bool) -> Array:
	var data: Array = []
	var with_uv := true
	for p: Array in parts:
		var bm := p[3] as BaseMaterial3D
		if not plain and (bm == null or bm.normal_enabled or bm.anisotropy_enabled or bm.heightmap_enabled):
			return []
		var a := (p[0] as Mesh).surface_get_arrays(p[1])
		if a[Mesh.ARRAY_INDEX] == null or a[Mesh.ARRAY_NORMAL] == null:
			return []
		with_uv = with_uv and a[Mesh.ARRAY_TEX_UV] != null
		data.append(a)
	if not plain and not with_uv:
		return []
	# The biggest part first: its indices need no offset (the loop below is
	# the slow part).
	var order := range(parts.size())
	order.sort_custom(func(x: int, y: int) -> bool:
		return (data[x][Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > (data[y][Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for k: int in order:
		var a: Array = data[k]
		var xf: Transform3D = parts[k][2]
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n := pv.size()
		var off := v.size()
		if xf == Transform3D.IDENTITY:
			v.append_array(pv)
			nrm.append_array(a[Mesh.ARRAY_NORMAL])
		else:
			v.append_array(xf * pv)
			nrm.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		if with_uv:
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
		if plain:
			var m := parts[k][3] as StandardMaterial3D
			var c := PackedColorArray()
			c.resize(n)
			c.fill(Color(m.albedo_color.r, m.albedo_color.g, m.albedo_color.b, 1.0))
			col.append_array(c)
			var mr := PackedVector2Array()
			mr.resize(n)
			mr.fill(Vector2(m.metallic, m.roughness))
			uv2.append_array(mr)
		var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var base := idx.size()
		idx.append_array(ii)
		if off > 0:
			for j in ii.size():
				idx[base + j] += off
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = nrm
	if with_uv:
		out[Mesh.ARRAY_TEX_UV] = uv
	if plain:
		out[Mesh.ARRAY_COLOR] = col
		out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = idx
	return out


## Merges `mi`'s own surfaces (a moving part: a wheel, the steering wheel):
## all its plain ones into one. The node stays; its mesh is replaced.
static func merge_instance(mi: MeshInstance3D) -> void:
	if off():
		return
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mi.material_override != null or mesh.get_blend_shape_count() > 0:
		return
	if not _mergeable(mesh):
		return
	var buckets: Array = []
	var by_key := {}
	# (Each instance of a model scene gets its own copy of the meshes: the
	# imported path names the same one.)
	var sig := PackedStringArray([mesh.resource_path if mesh.resource_path != "" else str(mesh.get_instance_id())])
	for s in mesh.get_surface_count():
		var m := _active(mi, mesh, s)
		var key: String
		if is_plain(m):
			key = "p:" + _variant(m)
			var sm := m as StandardMaterial3D
			sig.append("%d:%s:%s:%s:%s" % [s, key, sm.albedo_color.to_html(), sm.metallic, sm.roughness])
		else:
			key = "m:%d" % (m.get_instance_id() if m else 0)
		if not by_key.has(key):
			by_key[key] = buckets.size()
			buckets.append({"plain": key.substr(2) if key.begins_with("p:") else "", "parts": [], "mat": m})
		if key.begins_with("m:"):
			sig.append("%d:m%d" % [s, by_key[key]])
		(buckets[by_key[key]]["parts"] as Array).append([mesh, s, Transform3D.IDENTITY, m])
	if buckets.size() == mesh.get_surface_count():
		return # nothing to merge
	var key_all := ";".join(sig)
	var merged: ArrayMesh = _cache.get(key_all)
	if merged == null:
		merged = _build(buckets)
		_cache[key_all] = merged
	mi.mesh = merged
	for i in buckets.size():
		var b: Dictionary = buckets[i]
		mi.set_surface_override_material(i, material_for(b["mat"]) if b["plain"] != "" else b["mat"])


## Merges the parts of `model` that do not move against it. `keep(node)`:
## true for a node that stays separate with everything under it. `key`: the
## same key for the same model built the same way (the merged mesh is then
## made once and shared). Returns the merged nodes.
static func merge_static(model: Node3D, keep: Callable, key := "") -> Array[MeshInstance3D]:
	var donors: Array[MeshInstance3D] = []
	if off():
		return []
	_collect(model, model, keep, donors)
	# Groups: what must be the same for one instance to draw them.
	var groups := {} # group key -> {opaque: buckets, by_key, alpha: {mat id: buckets}}
	var order: Array = []
	var sig := PackedStringArray([key])
	for mi in donors:
		var mesh := mi.mesh
		var xf := Car.chain_to(mi, model)
		var gk := "%d|%d|%s|%s" % [mi.layers, mi.cast_shadow, mi.visibility_range_begin, mi.visibility_range_end]
		if not groups.has(gk):
			groups[gk] = {"opaque": [], "by_key": {}, "alpha": [], "alpha_key": {}, "src": mi}
			order.append(gk)
		var g: Dictionary = groups[gk]
		for s in mesh.get_surface_count():
			var m := _active(mi, mesh, s)
			var bk: String
			var list: Array
			var index: Dictionary
			if _transparent(m):
				bk = "a:%d" % m.get_instance_id()
				list = g["alpha"]
				index = g["alpha_key"]
			elif is_plain(m) and not _named(mesh, s, keep):
				bk = "p:" + _variant(m)
				list = g["opaque"]
				index = g["by_key"]
			else:
				bk = "m:%d" % (m.get_instance_id() if m else 0)
				list = g["opaque"]
				index = g["by_key"]
			if not index.has(bk):
				index[bk] = list.size()
				list.append({"plain": bk.substr(2) if bk.begins_with("p:") else "", "parts": [], "mat": m})
			(list[index[bk]]["parts"] as Array).append([mesh, s, xf, m])
			if key != "":
				var tag := bk
				if bk.begins_with("p:"):
					var sm := m as StandardMaterial3D
					tag += ":%s:%s:%s" % [sm.albedo_color.to_html(), sm.metallic, sm.roughness]
				else:
					# The structure, not the instance: the same for every car of
					# this model (its materials come from the same table).
					tag = bk.substr(0, 2) + str(index[bk])
				sig.append("%s/%s/%d/%s" % [gk, model.get_path_to(mi), s, tag])
	var made: Array[MeshInstance3D] = []
	for gk in order:
		var g: Dictionary = groups[gk]
		var src: MeshInstance3D = g["src"]
		var sets := [["Merged", g["opaque"]]]
		for b in g["alpha"]:
			sets.append(["MergedGlass", [b]])
		var si := 0
		for st: Array in sets:
			var buckets: Array = st[1]
			if buckets.is_empty():
				continue
			var ck := "%s#%s#%d" % [";".join(sig), gk, si]
			si += 1
			var mesh: ArrayMesh = _cache.get(ck) if key != "" else null
			if mesh == null:
				mesh = _build(buckets)
				if key != "":
					_cache[ck] = mesh
			var out := MeshInstance3D.new()
			out.name = st[0]
			out.mesh = mesh
			out.layers = src.layers
			out.cast_shadow = src.cast_shadow
			out.visibility_range_begin = src.visibility_range_begin
			out.visibility_range_end = src.visibility_range_end
			out.lod_bias = src.lod_bias
			for i in buckets.size():
				var b: Dictionary = buckets[i]
				out.set_surface_override_material(i, material_for(b["mat"]) if b["plain"] != "" else b["mat"])
			model.add_child(out)
			made.append(out)
	for mi in donors:
		mi.get_parent().remove_child(mi)
		mi.free()
	return made


## A surface whose imported material `keep` names (keep.call(name) with
## the material's resource name, e.g. "lamp_red": lit by state).
static func _named(mesh: Mesh, s: int, keep: Callable) -> bool:
	var src := mesh.surface_get_material(s)
	return src != null and src.resource_name != "" and bool(keep.call(StringName("@" + src.resource_name)))


static func _collect(n: Node, model: Node3D, keep: Callable, out: Array[MeshInstance3D]) -> void:
	for c in n.get_children():
		if not (c is Node3D) or bool(keep.call(c.name)):
			continue
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if _donor(mi):
				out.append(mi)
		_collect(c, model, keep, out)


static func _donor(mi: MeshInstance3D) -> bool:
	if not (mi.mesh is ArrayMesh) or mi.material_override != null or not mi.visible or mi.get_child_count() > 0:
		return false
	if (mi.mesh as ArrayMesh).get_blend_shape_count() > 0 or mi.skin != null:
		return false
	return _mergeable(mi.mesh)


## Triangles without custom vertex channels (the traffic-only vehicles'
## "keep_" materials read them; SurfaceTool does not carry them over).
static func _mergeable(mesh: Mesh) -> bool:
	const CUSTOM := Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 \
			| Mesh.ARRAY_FORMAT_CUSTOM3
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES or mesh.surface_get_format(s) & CUSTOM:
			return false
	return true


## Merges `nodes` (MeshInstance3D children of `parent`, each drawn with its
## material_override or its surfaces' materials) into one new child of
## `parent`: plain surfaces into one, the rest by material. The nodes are
## freed.
## `cache_key`: the same for the same nodes of the same model (the mesh is
## then made once).
static func combine(nodes: Array, parent: Node3D, node_name: String, cache_key := "") -> MeshInstance3D:
	if off():
		return nodes[0]
	var buckets: Array = []
	var by_key := {}
	var sig := PackedStringArray([cache_key])
	for n: MeshInstance3D in nodes:
		var xf := Car.chain_to(n, parent)
		for s in n.mesh.get_surface_count():
			var m: Material = n.material_override if n.material_override else _active(n, n.mesh, s)
			var key := ("p:" + _variant(m)) if is_plain(m) else "m:%d" % (m.get_instance_id() if m else 0)
			if not by_key.has(key):
				by_key[key] = buckets.size()
				buckets.append({"plain": key.substr(2) if key.begins_with("p:") else "", "parts": [], "mat": m})
			(buckets[by_key[key]]["parts"] as Array).append([n.mesh, s, xf, m])
			if cache_key != "":
				var tag := "m%d" % by_key[key]
				if key.begins_with("p:"):
					var sm := m as StandardMaterial3D
					tag = "%s:%s:%s:%s" % [key, sm.albedo_color.to_html(), sm.metallic, sm.roughness]
				sig.append("%s/%d/%s" % [parent.get_path_to(n), s, tag])
	var out := MeshInstance3D.new()
	out.name = node_name
	var ck := ";".join(sig)
	var mesh: ArrayMesh = _cache.get(ck) if cache_key != "" else null
	if mesh == null:
		mesh = _build(buckets)
		if cache_key != "":
			_cache[ck] = mesh
	out.mesh = mesh
	var first: MeshInstance3D = nodes[0]
	out.layers = first.layers
	out.cast_shadow = first.cast_shadow
	for i in buckets.size():
		var b: Dictionary = buckets[i]
		out.set_surface_override_material(i, material_for(b["mat"]) if b["plain"] != "" else b["mat"])
	for n: MeshInstance3D in nodes:
		n.get_parent().remove_child(n)
		n.free()
	parent.add_child(out) # (after: its name stays free)
	return out


## "--no-merge": the parts as the model has them (before / after pictures).
static func off() -> bool:
	return "--no-merge" in OS.get_cmdline_user_args()
