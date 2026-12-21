
extends Area3D
signal collected

@export var star_radius = 0.5
@export var inner_radius = 0.22
@export var star_depth = 0
@export var rotation_speed = 1.5
@export var center_height = 0.15
@export var outer_height = 0.05
@export var inner_height = 0.05

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D


func _ready():
	create_star()

	body_entered.connect(_on_body_entered)


func _on_body_entered(body):
	if body is CharacterBody3D:
		print("Капибара нашла звёздочку!")
		collected.emit()
		queue_free()




func create_star():
	var vertices = PackedVector3Array()

	# Создаём 10 точек контура звезды
	for i in range(10):
		var angle = deg_to_rad(90.0 - i * 36.0)
		var radius = star_radius if i % 2 == 0 else inner_radius
		var height = outer_height if i % 2 == 0 else inner_height

		vertices.append(Vector3(
			cos(angle) * radius,
			sin(angle) * radius,
			height
		))

	var half_depth = star_depth / 2.0

	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Центральные вершины передней и задней сторон
	var front_center = Vector3(0, 0, half_depth + center_height)
	var back_center = Vector3(0, 0, -half_depth - center_height)

	# Передняя и задняя поверхности
	for i in range(10):
		var next = (i + 1) % 10

		var front_a = Vector3(
			vertices[i].x,
			vertices[i].y,
			half_depth + vertices[i].z
		)

		var front_b = Vector3(
			vertices[next].x,
			vertices[next].y,
			half_depth + vertices[next].z
		)

		var back_a = Vector3(
			vertices[i].x,
			vertices[i].y,
			-half_depth - vertices[i].z
		)

		var back_b = Vector3(
			vertices[next].x,
			vertices[next].y,
			-half_depth - vertices[next].z
		)

		# Передний треугольник
		st.add_vertex(front_center)
		st.add_vertex(front_b)
		st.add_vertex(front_a)

		# Задний треугольник
		st.add_vertex(back_center)
		st.add_vertex(back_a)
		st.add_vertex(back_b)

		# Боковые грани
		st.add_vertex(front_a)
		st.add_vertex(back_b)
		st.add_vertex(back_a)

		st.add_vertex(front_a)
		st.add_vertex(front_b)
		st.add_vertex(back_b)

	st.generate_normals()

	var star_mesh = st.commit()
	mesh_instance.mesh = star_mesh

	var material = StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color.GOLD
	#Color(1.0, 0.85, 0.35) #Color.GOLD
	material.metallic = 0.45
	material.roughness = 0.2
	material.metallic_specular = 0.5
	material.emission_enabled = true
	material.emission = Color.GOLD
	material.emission_energy_multiplier = 0.2

	mesh_instance.material_override = material



func _process(delta):
	rotation.y += rotation_speed * delta
