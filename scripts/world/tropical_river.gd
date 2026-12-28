extends RefCounted
## All water is shallow enough to walk; gentle sandy fords are even shallower.
const WATER_LEVEL := -0.30
const WATER_SHADER = preload("res://scripts/world/tropical_water.gdshader")
static func half_width(world: Node3D) -> float:
	return clampf(world.world_size.x*0.026,1.0,4.0)
static func center_x(world: Node3D, z: float) -> float:
	var phase := float(posmod(world.active_seed,1009))/1009.0*TAU
	var t: float = z/world.world_size.y*TAU
	var x: float = world.world_size.x*(0.22+sin(t+phase)*0.035+sin(t*2.0+phase)*0.012)
	return clampf(x,minf(world.start_clearing_radius+half_width(world)+3.0,world.world_size.x*0.35),world.world_size.x*0.5-half_width(world)-1.0)
static func is_dry(world: Node3D, point: Vector2, clearance: float = 0.0) -> bool:
	return absf(point.x-center_x(world,point.y)) > half_width(world)+clearance
static func height(world: Node3D, x: float, z: float, base: float) -> float:
	var distance := absf(x-center_x(world,z))
	var width := half_width(world)
	var ford := 1.0-smoothstep(1.4,3.5,minf(absf(z-world.world_size.y*0.23),absf(z+world.world_size.y*0.23)))
	var bed := WATER_LEVEL-lerpf(0.28,0.10,ford)
	var channel := lerpf(bed,WATER_LEVEL+0.08,smoothstep(maxf(0.0,width-1.2),width+0.4,distance))
	return lerpf(channel,base,smoothstep(width+0.4,width+5.0,distance))
static func create(world: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := maxi(24,ceili(world.world_size.y/1.5))
	for i in range(segments):
		var a: float = -world.world_size.y*0.5+world.world_size.y*i/segments
		var b: float = -world.world_size.y*0.5+world.world_size.y*(i+1)/segments
		var points: Array[Vector3] = []
		for corner in [Vector2(-1,a),Vector2(1,a),Vector2(-1,b),Vector2(1,b)]:
			points.append(Vector3(center_x(world,corner.y)+corner.x*half_width(world),WATER_LEVEL,corner.y))
		for index in [0,2,1,1,2,3]:
			surface.set_uv(Vector2(0 if index%2 == 0 else 1,points[index].z))
			surface.add_vertex(points[index])
	var water := MeshInstance3D.new()
	water.name = "TropicalRiver"
	water.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(water)
