extends SceneTree
## Regenerate committed Android PNGs from the editable SVG artwork:
## godot --headless --path . --script res://tools/branding/generate_icons.gd

const BRANDING := "res://assets/branding/"
const OUTPUT := BRANDING + "android/"
const ICONS := {
	"icon.svg": {"file": "icon_192.png", "size": 192},
	"adaptive_foreground.svg": {"file": "foreground_432.png", "size": 432},
	"adaptive_background.svg": {"file": "background_432.png", "size": 432},
	"adaptive_monochrome.svg": {"file": "monochrome_432.png", "size": 432},
}


func _initialize() -> void:
	var directory_error := DirAccess.make_dir_recursive_absolute(OUTPUT)
	if directory_error != OK:
		push_error("Cannot create icon output directory: %s" % error_string(directory_error))
		quit(1)
		return
	for source: String in ICONS:
		var specification: Dictionary = ICONS[source]
		var image := Image.new()
		var size: int = specification.size
		# Rasterize at 2x the target resolution before downsampling for smooth edges.
		var svg := FileAccess.get_file_as_string(BRANDING + source)
		var raster_error := image.load_svg_from_string(svg, float(size * 2) / 512.0)
		if raster_error != OK:
			push_error("Cannot rasterize %s: %s" % [source, error_string(raster_error)])
			quit(1)
			return
		image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		var destination: String = OUTPUT + specification.file
		var save_error := image.save_png(destination)
		if save_error != OK:
			push_error("Cannot write %s: %s" % [destination, error_string(save_error)])
			quit(1)
			return
		print("Generated %s (%dx%d)" % [destination, size, size])
	print("WordTrail Android icons generated successfully.")
	quit()
