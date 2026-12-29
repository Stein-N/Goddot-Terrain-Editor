extends DirectionalLight3D
## Adapts the sun to the device.
##
## On phones two shadow splits up to 50 m are enough. Each split draws the entire surroundings once more.
##
## With OpenGL the light is adjusted. Godot falls back to it by itself on older phones. There, a sun with
## shadows is only added after the conversion for the screen, otherwise everything would be far too bright.
## The values are tuned on the example scene so that it looks almost the same as with Vulkan.

const SHADOW_PHONE := 50.0 ## How far shadows reach on phones, in meters.
const STRENGTH := 0.365
const COLOR := Color(0.98, 0.68, 0.68)
const SKY := 0.8 ## How much of the sky's light remains.


func _ready() -> void:
	if OS.has_feature("mobile"):
		directional_shadow_mode = SHADOW_PARALLEL_2_SPLITS
		directional_shadow_max_distance = minf(directional_shadow_max_distance, SHADOW_PHONE)
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or not shadow_enabled:
		return
	light_energy *= STRENGTH
	light_color *= COLOR
	var surroundings := get_world_3d().environment
	if surroundings:
		surroundings.ambient_light_color = Color.BLACK
		surroundings.ambient_light_sky_contribution = SKY
