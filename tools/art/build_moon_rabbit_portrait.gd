@tool
extends SceneTree

func _initialize() -> void:
	build.call_deferred()

func build() -> void:
	var texture := load("res://assets/portraits/companions/rabbit.png") as Texture2D
	var source := texture.get_image() if texture != null else null
	if source == null:
		push_error("Rabbit portrait is missing")
		quit(1)
		return
	var image: Image = source
	image.resize(512, 512)
	image.convert(Image.FORMAT_RGBA8)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var color := image.get_pixel(x, y)
			var luminance := color.r * 0.30 + color.g * 0.59 + color.b * 0.11
			var silver := Color(
				0.50 + luminance * 0.42,
				0.68 + luminance * 0.30,
				0.88 + luminance * 0.12,
				color.a
			)
			var moon := silver.lerp(Color(0.82, 0.91, 1.0, color.a), 0.30)
			if luminance > 0.38:
				moon = moon.lerp(Color(0.92, 0.96, 1.0, color.a), 0.35)
			image.set_pixel(x, y, moon)
	var path := "res://assets/portraits/companions/moon_rabbit.png"
	var error := image.save_png(path)
	if error != OK:
		push_error("Unable to save moon rabbit portrait")
		quit(1)
		return
	print("MOON RABBIT PORTRAIT: 512x512")
	quit()
