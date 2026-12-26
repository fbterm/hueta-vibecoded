class_name CSMeshMerge
## Bakes many small static meshes into a few big ones (one per material and map chunk).

static func _key(m: Material) -> String:
	var s := m as StandardMaterial3D
	if s == null:
		return str(m.get_instance_id())
	return str([s.albedo_color, s.albedo_texture, s.roughness, s.metallic, s.emission_enabled, s.emission,
		s.emission_energy_multiplier, s.shading_mode, s.transparency, s.cull_mode, s.rim_enabled,
		s.uv1_triplanar, s.uv1_world_triplanar, s.uv1_scale, s.texture_filter])

## deep = false merges only direct children, so animated pivots stay separate.
static func merge(root: Node3D, deep: bool = false, chunk: float = 0.0) -> void:
	var found: Array = root.find_children("*", "MeshInstance3D", true, false) if deep else root.get_children()
	var groups: Dictionary = {}
	for node in found:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override == null or not mi.visible or mi.get_child_count() > 0:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		while p != root:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var cell := Vector2i.ZERO
		if chunk > 0.0:
			cell = Vector2i(floori(xf.origin.x / chunk), floori(xf.origin.z / chunk))
		var key := [_key(mi.material_override), cell, mi.cast_shadow]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([mi, xf])
	for key in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		for item in list:
			var mesh: Mesh = item[0].mesh
			var xf: Transform3D = item[1]
			var nb := xf.basis.inverse().transposed()
			for surf in mesh.get_surface_count():
				var a := mesh.surface_get_arrays(surf)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var t: Variant = a[Mesh.ARRAY_TEX_UV]
				var idx: Variant = a[Mesh.ARRAY_INDEX]
				var base := verts.size()
				for i in v.size():
					verts.append(xf * v[i])
					normals.append((nb * n[i]).normalized())
					uvs.append(t[i] if t != null and t.size() > i else Vector2.ZERO)
				if idx != null and idx.size() > 0:
					for i in idx:
						indices.append(base + i)
				else:
					for i in v.size():
						indices.append(base + i)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var merged := MeshInstance3D.new()
		merged.mesh = out
		merged.material_override = list[0][0].material_override
		merged.cast_shadow = list[0][0].cast_shadow
		root.add_child(merged)
		for item in list:
			item[0].get_parent().remove_child(item[0])
			item[0].queue_free()
