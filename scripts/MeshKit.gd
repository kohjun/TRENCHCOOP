extends RefCounted

## Procedural mesh toolkit: rounded (bevelled) boxes, lathe solids, merged composites and
## generated particle textures. Everything is cached so thousands of props stay cheap.

static var _cache: Dictionary = {}


static func rounded_box(size: Vector3, radius: float = 0.04, seg: int = 3) -> ArrayMesh:
	var h: Vector3 = size * 0.5
	var r: float = clampf(radius, 0.001, minf(h.x, minf(h.y, h.z)) - 0.0005)
	if r <= 0.001:
		r = 0.001
	var key: String = "rb|%.3f|%.3f|%.3f|%.3f|%d" % [size.x, size.y, size.z, r, seg]
	if _cache.has(key):
		return _cache[key]

	var axis_coords: Array = []
	for ax in range(3):
		var ha: float = h[ax]
		var inner: float = ha - r
		var lst: PackedFloat32Array = PackedFloat32Array()
		for k in range(seg, -1, -1):
			lst.append(-inner - r * tan(float(k) / float(seg) * PI * 0.25))
		for k in range(0, seg + 1):
			lst.append(inner + r * tan(float(k) / float(seg) * PI * 0.25))
		axis_coords.append(lst)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var inner_h := Vector3(h.x - r, h.y - r, h.z - r)

	# w axis, u axis, v axis
	var faces := [[0, 2, 1], [1, 0, 2], [2, 0, 1]]
	for f in faces:
		var w: int = f[0]
		var u: int = f[1]
		var v: int = f[2]
		var cu: PackedFloat32Array = axis_coords[u]
		var cv: PackedFloat32Array = axis_coords[v]
		var eu := Vector3.ZERO
		eu[u] = 1.0
		var ev := Vector3.ZERO
		ev[v] = 1.0
		for sgn in [-1.0, 1.0]:
			var fn := Vector3.ZERO
			fn[w] = sgn
			var flip: bool = eu.cross(ev).dot(fn) > 0.0
			var base: int = verts.size()
			var nu: int = cu.size()
			var nv: int = cv.size()
			for j in range(nv):
				for i in range(nu):
					var p := Vector3.ZERO
					p[w] = sgn * h[w]
					p[u] = cu[i]
					p[v] = cv[j]
					var q := Vector3(
						clampf(p.x, -inner_h.x, inner_h.x),
						clampf(p.y, -inner_h.y, inner_h.y),
						clampf(p.z, -inner_h.z, inner_h.z)
					)
					var n: Vector3 = (p - q).normalized()
					verts.append(q + n * r)
					norms.append(n)
					uvs.append(Vector2((cu[i] + h[u]) / (2.0 * h[u]), 1.0 - (cv[j] + h[v]) / (2.0 * h[v])))
			for j in range(nv - 1):
				for i in range(nu - 1):
					var a: int = base + j * nu + i
					var b: int = a + 1
					var c: int = a + nu
					var d: int = c + 1
					if flip:
						idx.append_array(PackedInt32Array([a, c, b, b, c, d]))
					else:
						idx.append_array(PackedInt32Array([a, b, c, b, d, c]))

	var mesh: ArrayMesh = _commit(verts, norms, uvs, idx)
	_cache[key] = mesh
	return mesh


## Surface of revolution around Y. profile = [Vector2(radius, y), ...] from bottom to top.
static func lathe(profile: PackedVector2Array, segs: int = 16) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var n: int = profile.size()
	for i in range(n):
		var p: Vector2 = profile[i]
		var prev: Vector2 = profile[maxi(0, i - 1)]
		var next: Vector2 = profile[mini(n - 1, i + 1)]
		var tang: Vector2 = (next - prev)
		if tang.length() < 0.00001:
			tang = Vector2(0.0, 1.0)
		tang = tang.normalized()
		# outward normal in (r, y) plane = (tang.y, -tang.x)
		var nr: float = tang.y
		var ny: float = -tang.x
		for s in range(segs + 1):
			var ang: float = float(s) / float(segs) * TAU
			var cs: float = cos(ang)
			var sn: float = sin(ang)
			verts.append(Vector3(p.x * cs, p.y, p.x * sn))
			norms.append(Vector3(nr * cs, ny, nr * sn).normalized())
			uvs.append(Vector2(float(s) / float(segs), 1.0 - float(i) / float(maxi(1, n - 1))))
	for i in range(n - 1):
		for s in range(segs):
			var a: int = i * (segs + 1) + s
			var b: int = a + 1
			var c: int = a + segs + 1
			var d: int = c + 1
			# Clockwise winding in Godot. Reversing this exposes the backs of jars and pots.
			idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	return _commit(verts, norms, uvs, idx)


static func merge(parts: Array) -> ArrayMesh:
	# parts: Array of [Mesh, Transform3D]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		var m: Mesh = part[0]
		var xf: Transform3D = part[1]
		for si in range(m.get_surface_count()):
			st.append_from(m, si, xf)
	return st.commit()


static func xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	b = b.scaled(sc)
	return Transform3D(b, pos)


static func cyl(radius: float, height: float, segs: int = 14, top_radius: float = -1.0) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	return cm


static func sphere(radius: float, segs: int = 14, y_scale: float = 1.0) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0 * y_scale
	sm.radial_segments = segs
	sm.rings = maxi(4, segs / 2)
	return sm


static func _commit(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


# ---------------------------------------------------------------- stock product meshes

static func product_mesh(kind: String) -> ArrayMesh:
	var key: String = "prod|" + kind
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh
	match kind:
		"bottle":
			m = lathe(PackedVector2Array([
				Vector2(0.0, 0.0), Vector2(0.050, 0.0), Vector2(0.056, 0.012), Vector2(0.056, 0.15),
				Vector2(0.050, 0.185), Vector2(0.022, 0.225), Vector2(0.020, 0.262), Vector2(0.027, 0.266),
				Vector2(0.027, 0.292), Vector2(0.0, 0.296),
			]), 10)
		"jar":
			m = lathe(PackedVector2Array([
				Vector2(0.0, 0.0), Vector2(0.058, 0.0), Vector2(0.066, 0.014), Vector2(0.066, 0.118),
				Vector2(0.054, 0.136), Vector2(0.058, 0.140), Vector2(0.058, 0.170), Vector2(0.0, 0.176),
			]), 10)
		"bag":
			m = merge([
				[rounded_box(Vector3(0.16, 0.20, 0.085), 0.038, 2), xf(Vector3(0.0, 0.10, 0.0))],
				[rounded_box(Vector3(0.15, 0.035, 0.018), 0.008, 1), xf(Vector3(0.0, 0.212, 0.0))],
			])
		"tub":
			m = lathe(PackedVector2Array([
				Vector2(0.0, 0.0), Vector2(0.060, 0.0), Vector2(0.074, 0.085), Vector2(0.080, 0.088),
				Vector2(0.080, 0.102), Vector2(0.0, 0.108),
			]), 10)
		"pouch":
			m = merge([[rounded_box(Vector3(0.13, 0.15, 0.06), 0.028, 2), xf(Vector3(0.0, 0.075, 0.0))]])
		"loaf":
			m = merge([[rounded_box(Vector3(0.12, 0.10, 0.22), 0.048, 2), xf(Vector3(0.0, 0.05, 0.0))]])
		"fruit":
			m = merge([[sphere(0.058, 10, 0.92), xf(Vector3(0.0, 0.054, 0.0))]])
		"tall":
			m = lathe(PackedVector2Array([
				Vector2(0.0, 0.0), Vector2(0.040, 0.0), Vector2(0.046, 0.010), Vector2(0.046, 0.235),
				Vector2(0.036, 0.250), Vector2(0.036, 0.266), Vector2(0.0, 0.270),
			]), 10)
		_:
			m = merge([[rounded_box(Vector3(0.12, 0.12, 0.12), 0.02, 1), xf(Vector3(0.0, 0.06, 0.0))]])
	_cache[key] = m
	return m


static func product_height(kind: String) -> float:
	match kind:
		"bottle":
			return 0.30
		"jar":
			return 0.18
		"bag":
			return 0.23
		"tub":
			return 0.11
		"pouch":
			return 0.15
		"loaf":
			return 0.10
		"fruit":
			return 0.11
		"tall":
			return 0.27
	return 0.12


static func product_footprint(kind: String) -> Vector2:
	match kind:
		"bottle":
			return Vector2(0.125, 0.125)
		"jar":
			return Vector2(0.145, 0.145)
		"bag":
			return Vector2(0.18, 0.11)
		"tub":
			return Vector2(0.175, 0.175)
		"pouch":
			return Vector2(0.15, 0.085)
		"loaf":
			return Vector2(0.14, 0.24)
		"fruit":
			return Vector2(0.125, 0.125)
		"tall":
			return Vector2(0.105, 0.105)
	return Vector2(0.14, 0.14)


# ---------------------------------------------------------------- generated sprite textures

static func sprite_tex(kind: String, px: int = 64) -> ImageTexture:
	var key: String = "spr|%s|%d" % [kind, px]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c: float = float(px) * 0.5
	for y in range(px):
		for x in range(px):
			var dx: float = (float(x) + 0.5 - c) / c
			var dy: float = (float(y) + 0.5 - c) / c
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = 0.0
			match kind:
				"soft":
					a = pow(clampf(1.0 - d, 0.0, 1.0), 1.6)
				"dot":
					a = smoothstep(0.92, 0.72, d)
				"ring":
					a = smoothstep(0.16, 0.0, absf(d - 0.76))
				"star":
					var ang: float = atan2(dy, dx)
					var rad: float = 0.36 + 0.56 * pow(absf(cos(ang * 2.5)), 2.6)
					a = smoothstep(rad, rad - 0.14, d)
				"spark":
					var cross: float = maxf(
						smoothstep(0.10, 0.0, absf(dx)) * smoothstep(1.0, 0.1, absf(dy)),
						smoothstep(0.10, 0.0, absf(dy)) * smoothstep(1.0, 0.1, absf(dx))
					)
					a = maxf(cross, pow(clampf(1.0 - d * 2.2, 0.0, 1.0), 1.4))
				"flake":
					var fa: float = atan2(dy, dx)
					var arm: float = pow(absf(cos(fa * 3.0)), 14.0)
					var branch: float = pow(absf(cos(fa * 3.0)), 3.0) * smoothstep(0.10, 0.0, absf(d - 0.55))
					a = maxf(arm * smoothstep(0.95, 0.75, d), branch)
					a = maxf(a, smoothstep(0.2, 0.08, d))
				"drop":
					var w: float = 0.42 * sqrt(clampf((dy + 0.85) / 1.7, 0.0, 1.0)) * (1.0 if dy < 0.45 else sqrt(clampf(1.0 - pow((dy - 0.45) / 0.45, 2.0), 0.0, 1.0)))
					a = smoothstep(w, w - 0.12, absf(dx)) if w > 0.02 else 0.0
				"puff":
					var n1: float = sin(dx * 5.0 + 1.3) * cos(dy * 4.0 - 0.6) * 0.12
					a = pow(clampf(1.0 - (d + n1), 0.0, 1.0), 0.9) * 0.9
				"rect":
					a = 1.0 if (absf(dx) < 0.86 and absf(dy) < 0.52) else 0.0
				"streak":
					a = smoothstep(0.22, 0.0, absf(dx)) * smoothstep(1.0, 0.0, absf(dy))
				_:
					a = 1.0 if d < 0.9 else 0.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
