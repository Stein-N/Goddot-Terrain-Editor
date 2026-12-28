extends RefCounted
## Merkt sich eigene Modelle und Bilder auf dem Geraet. Jedes Teil ist eine Datei, die nach der Pruefsumme ihres Inhalts
## heisst, siehe terrain_lager.gd. Was gleich heisst, ist gleich und wird nie zweimal geladen.

const Lager := preload("res://addons/terrain_editor/terrain_lager.gd")
const HOECHSTENS := 1024 * 1024 * 1024 ## Darueber fliegt raus, was am laengsten niemand gebraucht hat.

var ordner := "user://teile"


func _init(wo := "") -> void:
	if wo:
		ordner = wo
	DirAccess.make_dir_recursive_absolute(ordner)


func hat(name_: String) -> bool:
	return FileAccess.file_exists(_pfad(name_))


func fehlende(teile: Dictionary) -> PackedStringArray:
	return PackedStringArray(teile.keys().filter(func(k: Variant) -> bool: return _ist_name(k) and not hat(k)))


## Nimmt nur an, was zu seinem Namen passt. Erst ganz geschrieben bekommt die Datei ihn, so bleibt nie eine halbe liegen.
func schreibe(name_: String, inhalt: PackedByteArray) -> bool:
	if not _ist_name(name_) or Lager.summe(inhalt) != name_:
		return false
	var neu := _pfad(name_) + ".neu"
	var datei := FileAccess.open(neu, FileAccess.WRITE)
	if datei == null or not datei.store_buffer(inhalt):
		return false
	datei.close()
	return DirAccess.rename_absolute(neu, _pfad(name_)) == OK


func lies(name_: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_pfad(name_)) if _ist_name(name_) and hat(name_) else PackedByteArray()


## Raeumt auf. "gebraucht" bleibt immer, von allem anderen zuerst das Aelteste nicht.
func raeume_auf(gebraucht: Dictionary, hoechstens := HOECHSTENS) -> void:
	var gross := 0
	var andere := []
	for datei in DirAccess.get_files_at(ordner):
		var pfad := ordner.path_join(datei)
		if datei.ends_with(".neu"):
			DirAccess.remove_absolute(pfad)
			continue
		var groesse := FileAccess.get_size(pfad)
		gross += groesse
		if not gebraucht.has(datei):
			andere.append([FileAccess.get_modified_time(pfad), groesse, pfad])
	andere.sort()
	for e: Array in andere:
		if gross <= hoechstens:
			break
		if DirAccess.remove_absolute(e[2]) == OK:
			gross -= e[1]


func _pfad(name_: String) -> String:
	return ordner.path_join(name_)


## Der Name kommt aus dem Netz und wird zum Dateinamen.
static func _ist_name(name_: Variant) -> bool:
	return name_ is String and name_.length() == 64 and name_.is_valid_hex_number()
