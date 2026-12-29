// Cross-fading between two LOD levels. Both levels split the pixels between them by the same pattern: what one leaves
// free, the other draws. That way there are neither holes nor see-through spots.

uniform float fade_from = 0.0; // From here on this level is fully there, in meters. 0: from the start.
uniform float fade_to = 0.0; // From here on it is fully replaced by the next one. 0: never.
uniform float fade_end = 0.0; // View distance of the model. 0: unlimited.
uniform float fade_details = 1.0;
uniform float fade_width = 0.3; // Fraction of the distance over which the change is spread.

bool fade_occluded(float spacing, vec2 pixel) {
	float pattern = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	float width = max(fade_width, 0.001);
	if (fade_from > 0.0) {
		float target = fade_from * fade_details;
		float there = smoothstep(target * (1.0 - width), target, spacing);
		// The two surfaces do not lie at exactly the same depth, a little overlap keeps the seam closed.
		if (there <= 0.0 || pattern > there + 0.03) {
			return true;
		}
	}
	if (fade_to > 0.0) {
		float target = fade_to * fade_details;
		if (pattern < smoothstep(target * (1.0 - width), target, spacing)) {
			return true;
		}
	}
	return fade_end > 0.0 && pattern < smoothstep(fade_end * (1.0 - width), fade_end, spacing);
}
