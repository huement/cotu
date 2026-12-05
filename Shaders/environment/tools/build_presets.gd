extends SceneTree
## Regenerates the ShaderMaterial presets in res://Shaders/environment/presets/.
## Run headless from the project root:
##   godot --headless --path . -s res://Shaders/environment/tools/build_presets.gd
## Tweak the values here (not in the .tres) so every preset keeps the same texel grid.

const SHADER_PATH: String = "res://Shaders/environment/pixel_ground.gdshader"
const PALETTE_PATH: String = "res://Shaders/environment/palettes/forest_20.png"
const OUT_DIR: String = "res://Shaders/environment/presets/"

## Shared by every preset so tiles and paths stay on one texel grid (16 art texels per metre).
const TEXELS_PER_TILE: float = 32.0
const TILE_SIZE_M: float = 2.0
const SNAP_UV: int = 0
const SNAP_WORLD: int = 1
## The grass textures are hand-made pixel art (tools/pixel_grass/paint_grass.py): 64 x 64 art
## pixels stored x4 in a 256 px PNG, already on the forest_20 palette. Half a texture per tile =
## exactly 32 art pixels per tile, so every painted pixel lands on one shader texel. They need no
## contrast stretch or texel noise (the shader's defaults are tuned for the old blurry photos).
const GRASS_TEXTURE_PARAMS: Dictionary = {
	"texture_repeats_per_tile": 0.5,
	"detail_contrast": 1.0,
	"texel_noise": 0.0,
}


func _init() -> void:
	var shader: Shader = load(SHADER_PATH) as Shader
	var palette: Texture2D = load(PALETTE_PATH) as Texture2D
	if shader == null or palette == null:
		push_error("build_presets: missing shader or palette")
		quit(1)
		return

	var presets: Dictionary[String, Dictionary] = {
		# --- Mesh UV snapping (default, per the art spec): drop-in for Materials/M_Grass*.tres on the
		# forest_mesh_tiles / ForestTileSet PlaneMeshes, whose UVs run 0..1 per 2 m tile.
		"PG_GrassGreen": {
			"snap_space": SNAP_UV,
			"albedo_texture": "res://resources/Textures/grass_green.png",
		},
		"PG_GrassMid": {
			"snap_space": SNAP_UV,
			"albedo_texture": "res://resources/Textures/grass_mid.png",
		},
		"PG_GrassWorn": {
			"snap_space": SNAP_UV,
			"albedo_texture": "res://resources/Textures/grass_worn.png",
		},
		# --- World XZ snapping: Kenney knature_mesh_library / path_wood*.glb surfaces. Their UVs are
		# inch-scaled planar projections with a different scale per surface (grass/dirt ~39.4,
		# dirtDark ~43.7 UV units per kit unit), so a UV grid cannot line up across them.
		# Kenney "grass" surface (ground_grass + the grass around path pieces).
		"PG_KGrass": {
			"snap_space": SNAP_WORLD,
			"albedo_texture": "res://resources/Textures/grass_green.png",
		},
		# Same surface, mid / worn grass: per-level overrides (PixelGroundApplier.surface_overrides)
		# for the gloomier maps (GloomReach, CastleHollow, BrokenBoneMarsh).
		"PG_KGrassMid": {
			"snap_space": SNAP_WORLD,
			"albedo_texture": "res://resources/Textures/grass_mid.png",
		},
		"PG_KGrassWorn": {
			"snap_space": SNAP_WORLD,
			"albedo_texture": "res://resources/Textures/grass_worn.png",
		},
		# Kenney nature "dirt" surface (path centre, wood path planks): flat colour + texel noise.
		"PG_Path": {
			"snap_space": SNAP_WORLD,
			"use_albedo_texture": false,
			"albedo_color": Color8(132, 98, 64),
			"texel_noise": 0.14,
		},
		# Kenney nature "dirtDark" surface (path edges / wood path frame).
		"PG_PathDark": {
			"snap_space": SNAP_WORLD,
			"use_albedo_texture": false,
			"albedo_color": Color8(92, 68, 46),
			"texel_noise": 0.12,
		},
	}

	var failed: bool = false
	for preset_name: String in presets:
		var mat := ShaderMaterial.new()
		mat.resource_name = preset_name
		mat.shader = shader
		mat.set_shader_parameter("texels_per_tile", TEXELS_PER_TILE)
		mat.set_shader_parameter("tile_size_m", TILE_SIZE_M)
		mat.set_shader_parameter("prefilter", 1)
		mat.set_shader_parameter("bayer_size", 0)
		mat.set_shader_parameter("dither_strength", 0.5)
		mat.set_shader_parameter("palette_mode", 1)
		mat.set_shader_parameter("palette_texture", palette)
		mat.set_shader_parameter("palette_size", palette.get_width())
		var params: Dictionary = presets[preset_name]
		if params.has("albedo_texture"):
			params.merge(GRASS_TEXTURE_PARAMS)
		for key: Variant in params:
			var value: Variant = params[key]
			if key == "albedo_texture":
				value = load(String(value)) as Texture2D
			mat.set_shader_parameter(StringName(key), value)
		var path: String = OUT_DIR + preset_name + ".tres"
		var err: Error = ResourceSaver.save(mat, path)
		if err != OK:
			push_error("build_presets: failed to save %s (%d)" % [path, err])
			failed = true
		else:
			_strip_null_parameters(path)
			print("build_presets: wrote ", path)
	quit(1 if failed else 0)


## ResourceSaver writes every unset uniform as `shader_parameter/x = null`; drop those lines so
## the .tres only lists what the preset overrides (unset uniforms use the shader defaults).
func _strip_null_parameters(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var kept: PackedStringArray = PackedStringArray()
	for line: String in text.split("\n"):
		if line.begins_with("shader_parameter/") and line.ends_with(" = null"):
			continue
		kept.append(line)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("build_presets: cannot rewrite %s" % path)
		return
	file.store_string("\n".join(kept))
	file.close()
