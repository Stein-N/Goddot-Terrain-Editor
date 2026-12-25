// Ueberblenden zwischen zwei LOD-Stufen. Beide Stufen teilen sich die Pixel nach demselben Muster auf: Was die eine
// freigibt, zeichnet die andere. So gibt es weder Loecher noch durchsichtige Stellen.

uniform float blende_von = 0.0; // Ab hier ist diese Stufe ganz da, in Metern. 0: von Anfang an.
uniform float blende_bis = 0.0; // Ab hier ist sie ganz durch die naechste ersetzt. 0: nie.
uniform float blende_ende = 0.0; // Sichtweite des Modells. 0: unbegrenzt.
uniform float blende_details = 1.0;
uniform float blende_breite = 0.3; // Anteil der Entfernung, ueber den sich der Wechsel zieht.

bool blende_verdeckt(float abstand, vec2 pixel) {
	float muster = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	float breite = max(blende_breite, 0.001);
	if (blende_von > 0.0) {
		float ziel = blende_von * blende_details;
		float da = smoothstep(ziel * (1.0 - breite), ziel, abstand);
		// Die beiden Oberflaechen liegen nicht ganz gleich tief, etwas Ueberlappung haelt die Naht dicht.
		if (da <= 0.0 || muster > da + 0.03) {
			return true;
		}
	}
	if (blende_bis > 0.0) {
		float ziel = blende_bis * blende_details;
		if (muster < smoothstep(ziel * (1.0 - breite), ziel, abstand)) {
			return true;
		}
	}
	return blende_ende > 0.0 && muster < smoothstep(blende_ende * (1.0 - breite), blende_ende, abstand);
}
