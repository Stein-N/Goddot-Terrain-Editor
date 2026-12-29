extends SceneTree
## Builds the page for the tablet and packs it into release/godot_terrain_editor_web.zip.
## Usage: godot --headless --path . --script res://tools/build_web.gd
## Needs the export template web_nothreads_release.zip from Godot's export templates in release/web_vorlage.

const Updater := preload("res://addons/terrain_editor/updater.gd")
const TEMPLATE := "res://release/web_vorlage/web_nothreads_release.zip"
const SIDE := "res://release/web"
const TARGET := "res://release/" + Updater.WEB_PACKAGE
const ICONS := "res://addons/terrain_editor/icons"
const REQUIRED: Array[String] = ["index.html", "index.js", "index.wasm", "index.pck"]


func _init() -> void:
	if not FileAccess.file_exists(TEMPLATE):
		_end_point("Missing: " + TEMPLATE)
		return
	DirAccess.make_dir_recursive_absolute(SIDE)
	for file in REQUIRED: # Otherwise a failed export would go unnoticed.
		if FileAccess.file_exists(SIDE.path_join(file)):
			DirAccess.remove_absolute(SIDE.path_join(file))
	var output := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--export-release", "Web", ProjectSettings.globalize_path(SIDE.path_join("index.html"))], output, true)
	for file in REQUIRED:
		if not FileAccess.file_exists(SIDE.path_join(file)):
			_end_point("The export did not create %s:\n%s" % [file, "\n".join(output)])
			return
	var zip := ZIPPacker.new()
	if zip.open(TARGET) != OK:
		_end_point("The package cannot be created.")
		return
	var files := {}
	for file in DirAccess.get_files_at(SIDE):
		if file.get_extension() != "import":
			files[file] = SIDE.path_join(file)
	for file in DirAccess.get_files_at(ICONS):
		if file.get_extension() == "svg":
			files["icons/" + file] = ICONS.path_join(file)
	for name_: String in files:
		if zip.start_file(name_) != OK or zip.write_file(FileAccess.get_file_as_bytes(files[name_])) != OK:
			_end_point("Could not pack %s." % name_)
			return
		zip.close_file()
	zip.close()
	print("%s: %d files, %d KB" % [TARGET.trim_prefix("res://"), files.size(), FileAccess.get_size(TARGET) / 1024])
	quit()


func _end_point(error: String) -> void:
	printerr("ERROR: " + error)
	quit(1)
