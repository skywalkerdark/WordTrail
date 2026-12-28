extends "res://scripts/world/woodland_assets.gd"
## Hand-built botanical silhouettes share the woodland mesh and wind format.
static var _tropical_cache := {}
static func mesh(kind: String, variant: int, detail: int = 0) -> Mesh:
	var key := "%s_%d_%d"%[kind,variant,detail]
	if not _tropical_cache.has(key):
		_tropical_cache[key] = load("res://scripts/world/tropical_assets.gd").new().build(kind,variant,detail)
	return _tropical_cache[key]

func frond(at: Vector3, axis: Vector3, width: float, color: Color, feathered: bool = false) -> void:
	var side := axis.normalized().cross(Vector3.UP).normalized()
	var segments := (2 if _detail > 0 else 3) if axis.length() < 1.2 else (3 if _detail > 0 else 7)
	if feathered:
		for j in range(1,segments+1):
			var t := float(j)/segments
			var point := at + axis*t + Vector3.UP*sin(t*PI)*0.5
			for sign_value in [-1.0,1.0]:
				leaf(point,side*sign_value*width*sin(t*PI*0.85)+axis.normalized()*0.25-Vector3.UP*t*0.15,width*0.12,color.lightened(t*0.07))
		return
	for j in range(segments):
		var a := float(j)/segments
		var b := float(j+1)/segments
		var p := at+axis*a+Vector3.UP*sin(a*PI)*0.65
		var q := at+axis*b+Vector3.UP*sin(b*PI)*0.65
		var wa := sin(a*PI)*width
		var wb := sin(b*PI)*width
		for sign_value in [-1.0,1.0]:
			if wa > 0.0001: tri(p,q,p+side*wa*sign_value-Vector3.UP*0.09,color)
			if wb > 0.0001: tri(q,q+side*wb*sign_value-Vector3.UP*0.09,p+side*wa*sign_value-Vector3.UP*0.09,color.lightened(0.055))

func tree(variant: int, trunks: bool) -> void:
	var heights := [7.8,6.4,7.3,4.6,9.0]
	var height: float = heights[variant]
	var crown := Vector3(0.24 if variant == 0 else 0.05,height,0.1)
	var bark: Color = [Color("9a7952"),Color("776947"),Color("6c6550"),Color("769154"),Color("84705a")][variant]
	if trunks:
		tube(Vector3(0,-0.15,0),crown,0.25 if variant != 3 else 0.20,0.11,bark)
	if variant <= 1:
		var count := 10 if variant == 0 else 9
		for i in range(count):
			var angle := i*TAU/count
			var outward := Vector3(cos(angle),0,sin(angle))
			var axis := outward*(3.2 if variant == 0 else 2.5)+Vector3.UP*(0.4 if i%3 == 0 else -0.75)
			if trunks: tube(crown,crown+axis*0.48,0.035,0.006,bark)
			elif variant == 0: frond(crown,axis,0.75,Color("287f4e"),true)
			else:
				for ray in range(7 if _detail == 0 else 4):
					var turn := (float(ray)/(6 if _detail == 0 else 3)-0.5)*1.25
					leaf(crown+axis*0.40,axis.rotated(Vector3.UP,turn)*0.68,0.30,Color("3d9254").lightened(ray*0.01))
		if not trunks and variant == 0:
			for i in range(3): berry(crown+Vector3(cos(i*2.4)*0.22,-0.18,sin(i*2.4)*0.22),0.17,Color("926c38"))
	elif variant == 3:
		for i in range(10):
			var angle := i*2.399
			var at := crown-Vector3.UP*(i%4)*0.42
			var axis := Vector3(cos(angle)*2.6,0.1-(i%3)*0.30,sin(angle)*2.6)
			if trunks: tube(at,at+axis*0.42,0.032,0.008,bark)
			else: frond(at,axis,0.50,Color("41985d").lightened((i%3)*0.04))
	else:
		var count := 13 if variant == 2 else 16
		for i in range(count):
			var outward := Vector3(cos(i*2.399),0,sin(i*2.399))
			var at := Vector3(0,height-2.4+(i%4)*0.48,0)
			var end := at+outward*(2.1+(i%3)*0.30)+Vector3.UP*0.85
			if trunks:
				tube(at,end,0.06,0.012,bark)
				if variant == 2 and i%4 == 0: tube(end,end-Vector3.UP*2.5,0.016,0.008,Color("69804f"))
			else:
				for j in range(4 if _detail == 0 else 2):
					var offset := Vector3(cos(j*2.4)*0.38,(j%2)*0.18,sin(j*2.4)*0.38)
					for fan in range(3):
						var dir := outward.rotated(Vector3.UP,(fan-1)*1.4)*0.90+Vector3.UP*0.10
						leaf(end+offset,dir,0.37,Color("2d784a").lerp(Color("61a65d"),float((i+j+fan)%5)/5))

func shrub(variant: int) -> void:
	var count := 7 if variant != 3 else 8
	for i in range(count):
		var outward := Vector3(cos(i*2.399),0,sin(i*2.399))
		var top := outward*0.32+Vector3.UP*(1.45+(i%3)*0.23)
		tube(Vector3.ZERO,top,0.022,0.006,Color("497947"))
		if variant == 0:
			heart_leaf(top*0.72,outward*0.50+Vector3.UP*0.20,0.31,Color("28774f"))
			leaf(top,outward*0.30+Vector3.UP*0.22,0.23,Color("3a9258"))
		elif variant == 1:
			for j in range(3): heart_leaf(top*(0.4+j*0.3),outward.rotated(Vector3.UP,j-1)*0.55+Vector3.UP*0.20,0.25,Color("3b8658").lightened(j*0.035))
		elif variant == 3:
			for j in range(5 if _detail == 0 else 3): leaf(top*0.72,(outward.rotated(Vector3.UP,(j-2)*0.24))*0.58+Vector3.UP*0.40,0.14,Color("4d985b"))
		else:
			for j in range(3):
				var at := top*(0.3+j*0.30)
				var axis := outward.rotated(Vector3.UP,(j%2-0.5)*1.5)*0.52+Vector3.UP*0.18
				leaf(at,axis,0.16,Color("397956") if variant == 2 else Color("6a984d"))
				if variant == 4: leaf(at+Vector3.UP*0.008,axis*0.93,0.035,Color("d9b74d"))
			if variant == 2 and i%2 == 0:
				for j in range(3): blossom(top-Vector3.UP*j*0.09,0.12,3,Color("db5950"),Color("f0ae64"))

func grass(variant: int) -> void:
	var color: Color = [Color("44985a"),Color("79ac5e"),Color("3b8959"),Color("4e995c"),Color("4a8b55"),Color("7dbd6c"),Color("699952"),Color("4e996f"),Color("3d8754"),Color("97b75b")][variant]
	if variant in [3,4,7]:
		for i in range(3):
			var axis := Vector3(cos(i*2.399)*0.23,0.10+(i%2)*0.08,sin(i*2.399)*0.23)
			if variant == 3: heart_leaf(Vector3.UP*0.04,axis,0.11,color)
			elif variant == 4: frond(Vector3.ZERO,axis*1.6,0.12,color)
			else: leaf(Vector3.ZERO,axis,0.12,color)
	elif variant in [2,8]:
		for i in range(3 if _detail == 0 else 2):
			var axis := Vector3(cos(i*2.399)*0.28,0.22,sin(i*2.399)*0.28)
			frond(Vector3.ZERO,axis,0.12,color,variant == 2)
	else:
		for i in range(6 if _detail == 0 else 3):
			var angle := i*2.399
			var height := [0.48,0.60,0.4,0.2,0.2,0.30,0.72,0.2,0.3,0.40][variant] as float
			leaf(Vector3(cos(angle)*0.03,0,sin(angle)*0.03),Vector3(cos(angle)*0.13,height*(0.80+0.06*(i%4)),sin(angle)*0.13),0.055 if variant in [0,5] else 0.020,color.lightened((i%3)*0.025))

func flower(variant: int) -> void:
	var top := Vector3.UP*(0.42+variant*0.035)
	var green := Color("438858")
	tube(Vector3.ZERO,top,0.012,0.006,green)
	for i in range(2): leaf(top*(0.25+i*0.3),Vector3(0.21 if i == 0 else -0.21,0.12,0.02),0.085,green)
	match variant:
		0:
			blossom(top,0.24,5,Color("f46a79"),Color("ffdb6e"))
			tube(top,top+Vector3(0.02,0.15,0),0.009,0.008,Color("f8c863"))
		1:
			blossom(top,0.17,5,Color("ce98f1"),Color("ffdc79"),0.4)
			leaf(top,Vector3(0,-0.11,0.15),0.09,Color("f4c0ed"))
		2:
			for i in range(3):
				leaf(top,Vector3(0.17-i*0.06,0.20+i*0.025,0.02),0.04,Color("fba95a"))
			leaf(top,Vector3(-0.23,0.04,0),0.055,Color("6595db"))
		3:
			for i in range(4):
				var at := top-Vector3.UP*i*0.10
				leaf(at,Vector3(0.16 if i%2 == 0 else -0.16,0.05,0.02),0.065,Color("ef7050"))
		4: blossom(top,0.17,5,Color("fff1d3"),Color("f6cb60"),0.35)

func rock_color(at: Vector3, variant: int) -> Color:
	var base: Color = [Color("677b78"),Color("627e69"),Color("a79c81")][variant]
	var color := base.darkened(0.04*(0.5+sin(at.x*2+at.z)*0.5))
	if variant == 1: color = color.lerp(Color("4e8b50"),smoothstep(0.1,0.75,at.y+at.x*0.3-at.z*0.2)*0.8)
	return color
