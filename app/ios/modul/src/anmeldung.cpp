#include "oberflaeche.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void melde_an(ModuleInitializationLevel p_stufe) {
	if (p_stufe == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(TerrainOberflaeche);
	}
}

static void melde_ab(ModuleInitializationLevel p_stufe) {}

extern "C" GDExtensionBool GDE_EXPORT terrain_oberflaeche_init(GDExtensionInterfaceGetProcAddress p_hole, GDExtensionClassLibraryPtr p_bibliothek, GDExtensionInitialization *r_anmeldung) {
	GDExtensionBinding::InitObject init(p_hole, p_bibliothek, r_anmeldung);
	init.register_initializer(melde_an);
	init.register_terminator(melde_ab);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
