extends RefCounted
## Owned numeric snapshots only: no scene nodes, resources or rendering on a worker.
var tiles: Array = []
var surfaces: Array = []
var batches: Dictionary = {}
var build_usec := 0

func compute() -> void:
	var started := Time.get_ticks_usec()
	for parts in tiles:
		surfaces.append([bake(parts, batches, false), bake(parts, batches, true)])
	build_usec = Time.get_ticks_usec() - started

static func bake(parts: Array, data: Dictionary, low_detail: bool) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var batch: Dictionary = data[part.key]
		var source: Array = batch.far if low_detail else batch.near
		var transform: Transform3D = batch.transforms[part.index]
		var offset := vertices.size()
		var source_vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		vertices.append_array(transform * source_vertices)
		var uniform := transform.basis.is_conformal()
		var normal_basis := transform.basis.orthonormalized() if uniform else transform.basis.inverse().transposed()
		var transformed := Transform3D(normal_basis, Vector3.ZERO) * (source[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		if not uniform:
			for i in range(transformed.size()): transformed[i] = transformed[i].normalized()
		normals.append_array(transformed)
		var tint: Color = batch.colors[part.index] * batch.albedo
		var tinted := PackedColorArray()
		tinted.resize(source_vertices.size())
		var source_colors: PackedColorArray = source[Mesh.ARRAY_COLOR] if source[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if not source_colors.is_empty():
			if tint == Color.WHITE: tinted = source_colors
			else:
				for i in range(tinted.size()): tinted[i] = source_colors[i] * tint
		else: tinted.fill(tint)
		colors.append_array(tinted)
		var shifted := PackedInt32Array()
		if source[Mesh.ARRAY_INDEX] != null and not source[Mesh.ARRAY_INDEX].is_empty():
			shifted = source[Mesh.ARRAY_INDEX].duplicate()
			for i in range(shifted.size()): shifted[i] += offset
		else:
			shifted.resize(source_vertices.size())
			for i in range(shifted.size()): shifted[i] = offset + i
		indices.append_array(shifted)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
