extends SceneTree
## Packs addons/terrain_editor into release/godot_terrain_editor.zip and checks the package just like the update button does.
## Usage: godot --headless --path . --script res://tools/build_release.gd
## If this file is in the project, the update button takes it for the development project and overwrites nothing.

const Updater := preload("res://addons/terrain_editor/updater.gd")
const SOURCE := "res://addons/terrain_editor"
const TARGET := "res://release/godot_terrain_editor.zip"


func _init() -> void:
	var a := Updater.new()
	var version := a.version()
	a.free()
	DirAccess.make_dir_recursive_absolute(TARGET.get_base_dir())
	var files := Array(Updater._list(SOURCE)).filter(func(d: String) -> bool: return not d.get_file().begins_with(".") and d.get_extension() not in ["tmp", "bak"])
	files.sort()
	var zip := ZIPPacker.new()
	if zip.open(TARGET) != OK:
		_end_point("The package cannot be created.")
		return
	for file: String in files:
		if zip.start_file(Updater.FOLDER + file) != OK or zip.write_file(FileAccess.get_file_as_bytes(SOURCE.path_join(file))) != OK:
			_end_point("Could not pack %s." % file)
			return
		zip.close_file()
	zip.close()
	var package := Updater.check_package(TARGET, version)
	if package.error:
		_end_point(package.error)
		return
	if package.files.size() != files.size() or not package.files.has("LICENSE"):
		_end_point("Something is missing in the package.")
		return
	print("release/godot_terrain_editor.zip: version %s, %d files, %d KB, sha256 %s" % [version, files.size(), FileAccess.get_size(TARGET) / 1024, FileAccess.get_sha256(TARGET)])
	quit()


func _end_point(error: String) -> void:
	printerr("ERROR: " + error)
	quit(1)
