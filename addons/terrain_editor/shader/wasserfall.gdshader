shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Wasserfall: beginnt als Teil des Flusses, reisst im Fallen zu Straehnen auf und schaeumt am Fuss.
// UV: Bahn der Stroemung, siehe wasser_gemeinsam. UV2: Wassertiefe am Fluss und Hoehe ueber dem Becken in Metern.
// COLOR: r Einblenden ueber dem Fluss, g Schaum, b wie weit schon gefallen (0 bis 1), a Abstand zum Rand.

#include "wasser_gemeinsam.gdshaderinc"

void fragment() {
	float muster = straehnen(UV);
	float fall = COLOR.b;
	float tiefe = UV2.x;

	// Oben die Farbe des Flusses, im Fallen wird das Wasser duenn und hell.
	vec3 farbe = mix(wasserfarbe(tiefe), mix(farbe_tief, farbe_flach, 0.35 + 0.8 * muster), smoothstep(0.0, 0.5, fall));
	farbe *= 1.0 + (muster - 0.5) * 0.40;
	float schaum = schaumfetzen(muster, COLOR.g) * mix(0.8, 0.95, fall);
	// Weisser Rand, der oben in den Ufersaum uebergeht, und ein aufgewuehlter Fuss.
	float rand = min(COLOR.a, tiefe / 0.5);
	schaum = max(schaum, 1.0 - smoothstep(0.22, 0.42, rand + (muster - 0.5) * 0.5));
	schaum = max(schaum, (1.0 - smoothstep(0.0, 0.7, UV2.y + (muster - 0.5) * 1.8)) * step(0.3, fall));

	ALBEDO = mix(farbe, schaumfarbe(muster + 0.12 * (1.0 - fall)), schaum);
	ALPHA = mix(mix(0.97, 0.90, fall), 0.98, schaum) * COLOR.r;
	// Der Rand franst nach unten immer staerker aus.
	ALPHA *= smoothstep(0.0, 0.06, rand - muster * 0.45 * smoothstep(0.0, 0.4, fall));
	ROUGHNESS = mix(0.5, 0.8, schaum);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + (FRONT_FACING ? NORMAL : -NORMAL) * 0.8);
}
