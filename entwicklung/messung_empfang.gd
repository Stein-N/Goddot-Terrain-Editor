@tool
extends RefCounted
## Nimmt die Messwerte aus entwicklung/app_messung.gd an und haengt sie an eine Datei in release/messung, eine Zeile JSON je
## Eintrag. Jede Verbindung einer App beginnt mit ihrem Geraet und bekommt eine neue Datei.

const ORDNER := "res://release/messung"
const MAX_INHALT := 1024 * 1024

static var ordner := ORDNER ## Tests nehmen einen anderen.
static var datei := ""


static func nimm(inhalt: PackedByteArray) -> Dictionary:
	var json := JSON.new() # Anders als parse_string() schreibt das bei Unsinn keinen Fehler ins Protokoll.
	var liste: Variant = json.data if inhalt.size() <= MAX_INHALT and json.parse(inhalt.get_string_from_utf8()) == OK else null
	if not liste is Array or not liste.all(func(z: Variant) -> bool: return z is Dictionary and z.get("art") in ["geraet", "fenster"]):
		return { code = 400, inhalt = PackedByteArray() }
	# Im Editor oeffnet Windows Dateien zum Schreiben nur einmal zugleich. Darum bleibt sie fuer das ganze Paket offen.
	var f: FileAccess = null
	for z: Dictionary in liste:
		if z.art == "geraet" or datei.is_empty() or not FileAccess.file_exists(datei):
			f = null
			_beginne()
		if f == null:
			f = FileAccess.open(datei, FileAccess.READ_WRITE)
			if f == null:
				push_error("Terrain Editor: %s laesst sich nicht schreiben (%s)." % [datei, error_string(FileAccess.get_open_error())])
				return { code = 500, inhalt = PackedByteArray() }
			f.seek_end()
		f.store_line(JSON.stringify(z))
	return { code = 200, inhalt = PackedByteArray() }


static func _beginne() -> void:
	DirAccess.make_dir_recursive_absolute(ordner)
	var name_ := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	datei = ordner.path_join(name_ + ".jsonl")
	var nr := 1
	while FileAccess.file_exists(datei):
		nr += 1
		datei = ordner.path_join("%s_%d.jsonl" % [name_, nr])
	FileAccess.open(datei, FileAccess.WRITE)
	print("Terrain Editor: Messwerte vom Tablet landen in ", datei)
