extends SceneTree
## Packt addons/terrain_editor nach release/godot_terrain_editor.zip und prueft das Paket so, wie es der Update-Knopf tut.
## Aufruf: godot --headless --path . --script res://tools/release_bauen.gd
## Liegt diese Datei im Projekt, haelt der Update-Knopf es fuer das Entwicklungsprojekt und ueberschreibt nichts.

const Aktualisierung := preload("res://addons/terrain_editor/aktualisierung.gd")
const QUELLE := "res://addons/terrain_editor"
const ZIEL := "res://release/godot_terrain_editor.zip"


func _init() -> void:
	var a := Aktualisierung.new()
	var version := a.version()
	a.free()
	DirAccess.make_dir_recursive_absolute(ZIEL.get_base_dir())
	var dateien := Array(Aktualisierung._liste(QUELLE)).filter(func(d: String) -> bool: return not d.get_file().begins_with(".") and d.get_extension() not in ["tmp", "bak"])
	dateien.sort()
	var zip := ZIPPacker.new()
	if zip.open(ZIEL) != OK:
		_ende("Das Paket laesst sich nicht anlegen.")
		return
	for datei: String in dateien:
		if zip.start_file(Aktualisierung.ORDNER + datei) != OK or zip.write_file(FileAccess.get_file_as_bytes(QUELLE.path_join(datei))) != OK:
			_ende("Konnte %s nicht einpacken." % datei)
			return
		zip.close_file()
	zip.close()
	var paket := Aktualisierung.pruefe_paket(ZIEL, version)
	if paket.fehler:
		_ende(paket.fehler)
		return
	if paket.dateien.size() != dateien.size() or not paket.dateien.has("LICENSE"):
		_ende("Im Paket fehlt etwas.")
		return
	print("release/godot_terrain_editor.zip: Version %s, %d Dateien, %d KB, sha256 %s" % [version, dateien.size(), FileAccess.get_size(ZIEL) / 1024, FileAccess.get_sha256(ZIEL)])
	quit()


func _ende(fehler: String) -> void:
	printerr("FEHLER: " + fehler)
	quit(1)
