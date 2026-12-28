// Nachbau von StandardMaterial3D mit Ueberblendung. terrain_blende.gd setzt die Kopfzeilen und die Schalter davor.

uniform vec4 farbe : source_color = vec4(1.0);
uniform sampler2D textur : source_color, hint_default_white, FILTER, WIEDERHOLEN;
uniform float metall = 0.0;
uniform float glanz = 0.5;
uniform float rauheit = 1.0;
uniform sampler2D metall_textur : hint_default_white, FILTER, WIEDERHOLEN;
uniform vec4 metall_kanal = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D rau_textur : hint_default_white, FILTER, WIEDERHOLEN;
uniform vec4 rau_kanal = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 uv_groesse = vec3(1.0);
uniform vec3 uv_versatz = vec3(0.0);
#ifdef MIT_NORMALEN
uniform sampler2D normalen : hint_roughness_normal, FILTER, WIEDERHOLEN;
uniform float normalen_staerke = 1.0;
#endif
#ifdef MIT_LEUCHTEN
uniform vec4 leuchten : source_color = vec4(0.0);
uniform sampler2D leucht_textur : source_color, hint_default_black, FILTER, WIEDERHOLEN;
uniform float leucht_staerke = 1.0;
#endif
#ifdef MIT_AO
uniform sampler2D ao_textur : hint_default_white, FILTER, WIEDERHOLEN;
uniform vec4 ao_kanal = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_licht = 0.0;
#endif
#ifdef MIT_AUSSCHNITT
uniform float ausschnitt = 0.5;
#endif

void vertex() {
#ifdef PUNKTFARBEN_SRGB
	COLOR.rgb = OUTPUT_IS_SRGB ? COLOR.rgb : mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
#endif
	UV = UV * uv_groesse.xy + uv_versatz.xy;
}

void fragment() {
	if (blende_verdeckt(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec4 f = texture(textur, UV) * farbe;
#ifdef MIT_PUNKTFARBEN
	f *= COLOR;
#endif
#ifdef MIT_AUSSCHNITT
	if (f.a < ausschnitt) {
		discard;
	}
#endif
	ALBEDO = f.rgb;
	METALLIC = dot(texture(metall_textur, UV), metall_kanal) * metall;
	SPECULAR = glanz;
	ROUGHNESS = dot(texture(rau_textur, UV), rau_kanal) * rauheit;
#ifdef MIT_NORMALEN
	NORMAL_MAP = texture(normalen, UV).rgb;
	NORMAL_MAP_DEPTH = normalen_staerke;
#endif
#ifdef MIT_LEUCHTEN
	EMISSION = (leuchten.rgb + texture(leucht_textur, UV).rgb) * leucht_staerke;
#endif
#ifdef MIT_AO
	AO = dot(texture(ao_textur, UV), ao_kanal);
	AO_LIGHT_AFFECT = ao_licht;
#endif
}
