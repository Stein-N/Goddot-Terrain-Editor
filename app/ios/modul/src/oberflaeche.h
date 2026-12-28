// Zeigt die Bedienung der App in einem durchsichtigen WKWebView ueber dem Bild von Godot. Siehe app/app.gd.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/string.hpp>

class TerrainOberflaeche : public godot::RefCounted {
	GDCLASS(TerrainOberflaeche, godot::RefCounted)

	void *_innen = nullptr; // TerrainAnsicht, haelt alles aus UIKit.

protected:
	static void _bind_methods();

public:
	TerrainOberflaeche();
	~TerrainOberflaeche();

	void starte(const godot::String &p_html);
	void fuehre_aus(const godot::String &p_js);
	godot::String nimm();
	void scanne();
	void teile(const godot::String &p_pfad);
};
