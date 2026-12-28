extends RefCounted
## Steht fuer web_editor.gd dort, wo im Browser "terrainWeb" aus huelle.html steht: dieselben Namen, dieselben Werte.
## Was nur die Oberflaeche angeht, reicht er an sie weiter. Netz und Dateien uebernimmt die App selbst.

signal will_senden(inhalt: PackedByteArray)
signal will_teilen(inhalt: PackedByteArray)

var ruf: Callable ## Bekommt JavaScript fuer die Oberflaeche.
var post := PackedStringArray() ## Zeilen aus der Oberflaeche fuer den Editor.
var karten_paket := PackedByteArray()
var datei := "" ## Base64, zuletzt geoeffnet.


func _rufe(name_: String, werte := []) -> void:
	ruf.call("terrainWeb.%s(%s)" % [name_, ",".join(werte.map(als_js))])


## JSON ist gueltiges JavaScript. Nur zwei Zeilentrenner sind in alten Fassungen verboten.
static func als_js(wert: Variant) -> String:
	return JSON.stringify(wert).replace(char(0x2028), "\\u2028").replace(char(0x2029), "\\u2029")


func nimm() -> String:
	var aus := "\n".join(post)
	post.clear()
	return aus


func paket() -> String:
	var aus := Marshalls.raw_to_base64(karten_paket) if karten_paket else ""
	karten_paket = PackedByteArray()
	return aus


func geoeffnet() -> String:
	var aus := datei
	datei = ""
	return aus


func an_godot(base64: String) -> void: will_senden.emit(Marshalls.base64_to_raw(base64))
func exportiert(base64: String) -> void: will_teilen.emit(Marshalls.base64_to_raw(base64))

## Wie weit die Vorbereitung ist, siehe web_vorwaermen.gd.
func fortschritt(text: String, da: int, alles: int, mehr := "") -> void: _rufe("fortschritt", [text, da, alles, mehr])
func bereit(katalog: String, name_: String) -> void: _rufe("bereit", [katalog, name_])
func zustand(zurueck: bool, vor: bool, groesse: int) -> void: _rufe("zustand", [zurueck, vor, groesse])
func karten(json: String) -> void: _rufe("karten", [json])
func haenge(json: String) -> void: _rufe("haenge", [json])
func angeglichen(zahl: int) -> void: _rufe("angeglichen", [zahl])
func stand(bilder: float, text: String) -> void: _rufe("stand", [bilder, text])
func ungesendet(da: bool) -> void: _rufe("ungesendet", [da])
func frage_fassung() -> void: _rufe("frage_fassung")
func hinweis(text: String) -> void: _rufe("hinweis", [text])
func wert(was: String, neu: Variant) -> void: _rufe("wert", [was, neu])
func hoehe_genommen(hoehe: float) -> void: _rufe("hoehe_genommen", [hoehe])
func tiefe(text: String, warnt: bool) -> void: _rufe("tiefe", [text, warnt])
func form(json: String) -> void: _rufe("form", [json])
func toenungsform(da: bool) -> void: _rufe("toenungsform", [da])
func objekte(json: String) -> void: _rufe("objekte", [json])
func linie(json: String) -> void: _rufe("linie", [json])
func ueberzug(form: String, breit: float, hoch: float, weg: bool) -> void: _rufe("ueberzug", [form, breit, hoch, weg])
func spur(pfad: String, breit: float, hoch: float, art: String) -> void: _rufe("spur", [pfad, breit, hoch, art])
