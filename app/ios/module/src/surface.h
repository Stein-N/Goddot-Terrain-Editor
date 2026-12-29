// Shows the controls of the app in a transparent WKWebView on top of the Godot view. See app/app.gd.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/string.hpp>

class TerrainSurface : public godot::RefCounted {
	GDCLASS(TerrainSurface, godot::RefCounted)

	void *_inner = nullptr; // TerrainView, holds everything from UIKit.

protected:
	static void _bind_methods();

public:
	TerrainSurface();
	~TerrainSurface();

	void start_up(const godot::String &p_html);
	void execute(const godot::String &p_js);
	godot::String take();
	void scan();
	void share(const godot::String &p_path);
};
