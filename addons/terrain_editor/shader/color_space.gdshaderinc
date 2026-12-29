// Forward+ and Mobile work with linear colors, the Compatibility renderer (OpenGL) hands them out as sRGB and wants
// them back that way too. The shaders here always work in linear: colors and textures go through
// to_linear() when read, and the result through for_image(). Otherwise blends and fixed colors would turn out too dark there.

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); // Approximation without pow().
}

vec3 for_image(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}
#else
vec3 to_linear(vec3 c) {
	return c;
}

vec3 for_image(vec3 c) {
	return c;
}
#endif
