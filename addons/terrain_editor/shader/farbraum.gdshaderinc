// Forward+ und Mobile rechnen mit linearen Farben, der Compatibility-Renderer (OpenGL) gibt sie als sRGB her und will
// sie auch so zurueck. Die Shader hier rechnen immer linear: Farben und Texturen gehen beim Lesen durch
// ins_lineare() und das Ergebnis durch fuers_bild(). Sonst werden dort Mischungen und feste Farben zu dunkel.

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 ins_lineare(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); // Naeherung ohne pow().
}

vec3 fuers_bild(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}
#else
vec3 ins_lineare(vec3 c) {
	return c;
}

vec3 fuers_bild(vec3 c) {
	return c;
}
#endif
