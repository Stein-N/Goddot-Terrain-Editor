extends SceneTree
## Baut die Seite fuer das Tablet und packt sie nach release/godot_terrain_editor_web.zip.
## Aufruf: godot --headless --path . --script res://tools/web_bauen.gd
## Braucht die Exportvorlage web_nothreads_release.zip aus Godots Exportvorlagen in release/web_vorlage.

const Aktualisierung := preload("res://addons/terrain_editor/aktualisierung.gd")
const VORLAGE := "res://release/web_vorlage/web_nothreads_release.zip"
const SEITE := "res://release/web"
const ZIEL := "res://release/" + Aktualisierung.WEBPAKET
const ICONS := "res://addons/terrain_editor/icons"
const NOETIG: Array[String] = ["index.html", "index.js", "index.wasm", "index.pck"]


func _init() -> void:
	if not FileAccess.file_exists(VORLAGE):
		_ende("Es fehlt " + VORLAGE)
		return
	DirAccess.make_dir_recursive_absolute(SEITE)
	for datei in NOETIG: # Sonst fiele ein gescheiterter Export nicht auf.
		if FileAccess.file_exists(SEITE.path_join(datei)):
			DirAccess.remove_absolute(SEITE.path_join(datei))
	var ausgabe := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--export-release", "Web", ProjectSettings.globalize_path(SEITE.path_join("index.html"))], ausgabe, true)
	for datei in NOETIG:
		if not FileAccess.file_exists(SEITE.path_join(datei)):
			_ende("Der Export hat %s nicht angelegt:\n%s" % [datei, "\n".join(ausgabe)])
			return
	var zip := ZIPPacker.new()
	if zip.open(ZIEL) != OK:
		_ende("Das Paket laesst sich nicht anlegen.")
		return
	var dateien := {}
	for datei in DirAccess.get_files_at(SEITE):
		if datei.get_extension() != "import":
			dateien[datei] = SEITE.path_join(datei)
	for datei in DirAccess.get_files_at(ICONS):
		if datei.get_extension() == "svg":
			dateien["icons/" + datei] = ICONS.path_join(datei)
	for name_: String in dateien:
		if zip.start_file(name_) != OK or zip.write_file(FileAccess.get_file_as_bytes(dateien[name_])) != OK:
			_ende("Konnte %s nicht einpacken." % name_)
			return
		zip.close_file()
	zip.close()
	print("%s: %d Dateien, %d KB" % [ZIEL.trim_prefix("res://"), dateien.size(), FileAccess.get_size(ZIEL) / 1024])
	quit()


func _ende(fehler: String) -> void:
	printerr("FEHLER: " + fehler)
	quit(1)
