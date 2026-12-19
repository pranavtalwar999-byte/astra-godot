extends Node3D
## Veer's talwar: a curved single-edged blade, a short crossguard with langets, a wrapped grip and
## the disc pommel South Indian swords have. Origin is the middle of the grip; the blade runs +Y.

func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.8, 0.82)
	steel.metallic = 1.0
	steel.roughness = 0.22
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.83, 0.62, 0.28)
	gold.metallic = 0.9
	gold.roughness = 0.3
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.22, 0.12, 0.08)
	grip.roughness = 0.8
	# blade: a curved, tapering strip (8 segments), thicker at the spine
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 10
	const L := 0.82
	var prev := []
	for i in SEG + 1:
		var t := float(i) / SEG
		var y := 0.1 + t * L
		var curve := 0.09 * t * t                  # the talwar sweeps back towards the tip
		var w := lerpf(0.042, 0.012, pow(t, 1.6))
		if i == SEG:
			w = 0.0
		var spine := Vector3(-curve, y, 0)
		var edge := Vector3(-curve + w, y - w * 0.4, 0)
		var thick := lerpf(0.007, 0.002, t)
		var row := [spine + Vector3(0, 0, thick), spine - Vector3(0, 0, thick), edge]
		if i > 0:
			for f in [[0, 2], [2, 1]]:
				var a: Vector3 = prev[f[0]]
				var b: Vector3 = row[f[0]]
				var c: Vector3 = row[f[1]]
				var d: Vector3 = prev[f[1]]
				for v in [a, b, c, a, c, d]:
					st.add_vertex(v)
			# spine strip
			for v in [prev[0], prev[1], row[1], prev[0], row[1], row[0]]:
				st.add_vertex(v)
		prev = row
	st.generate_normals()
	var blade := MeshInstance3D.new()
	blade.mesh = st.commit()
	blade.material_override = steel
	add_child(blade)
	var bm := blade.material_override as StandardMaterial3D
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_part(BoxMesh.new(), Vector3(0.17, 0.025, 0.03), Vector3(0.0, 0.085, 0), gold)       # crossguard
	_part(BoxMesh.new(), Vector3(0.03, 0.06, 0.012), Vector3(0.0, 0.12, 0), gold)        # langet
	var g := CylinderMesh.new()
	g.top_radius = 0.016
	g.bottom_radius = 0.018
	g.height = 0.13
	_part(g, Vector3.ONE, Vector3(0, 0.0, 0), grip)
	var p := CylinderMesh.new()
	p.top_radius = 0.035
	p.bottom_radius = 0.035
	p.height = 0.012
	_part(p, Vector3.ONE, Vector3(0, -0.075, 0), gold)                                   # disc pommel
	var knob := SphereMesh.new()
	knob.radius = 0.012
	knob.height = 0.024
	_part(knob, Vector3.ONE, Vector3(0, -0.09, 0), gold)
	# trail anchors on the blade
	base_marker = Marker3D.new()
	base_marker.position = Vector3(0.0, 0.3, 0)
	add_child(base_marker)
	tip_marker = Marker3D.new()
	tip_marker.position = Vector3(-0.09, 0.92, 0)
	add_child(tip_marker)

var base_marker: Marker3D
var tip_marker: Marker3D

func _part(m: Mesh, size: Vector3, pos: Vector3, mat: Material) -> void:
	if m is BoxMesh:
		(m as BoxMesh).size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
