extends RefCounted
## Stands in for web_editor.gd where "terrainWeb" from huelle.html is in the browser: same names, same values.
## It passes on to the interface whatever only concerns the interface. The app itself handles network and files.

signal wants_send(content: PackedByteArray)
signal wants_share(content: PackedByteArray)

var invocation: Callable ## Receives JavaScript for the interface.
var post := PackedStringArray() ## Lines from the interface for the editor.
var map_package := PackedByteArray()
var file := "" ## Base64, opened most recently.


func _invoke(name_: String, values := []) -> void:
	invocation.call("terrainWeb.%s(%s)" % [name_, ",".join(values.map(as_js))])


## JSON is valid JavaScript. Only two line separators are forbidden in old versions.
static func as_js(value: Variant) -> String:
	return JSON.stringify(value).replace(char(0x2028), "\\u2028").replace(char(0x2029), "\\u2029")


func take() -> String:
	var out := "\n".join(post)
	post.clear()
	return out


func package() -> String:
	var out := Marshalls.raw_to_base64(map_package) if map_package else ""
	map_package = PackedByteArray()
	return out


func opened() -> String:
	var out := file
	file = ""
	return out


func at_godot(base64: String) -> void: wants_send.emit(Marshalls.base64_to_raw(base64))
func exported(base64: String) -> void: wants_share.emit(Marshalls.base64_to_raw(base64))

## How far the preparation has got, see web_warm_up.gd.
func progress(text: String, there: int, everything: int, more := "") -> void: _invoke("progress", [text, there, everything, more])
func ready(catalog: String, name_: String) -> void: _invoke("ready", [catalog, name_])
func status(back: bool, ahead: bool, size: int) -> void: _invoke("status", [back, ahead, size])
func maps(json: String) -> void: _invoke("maps", [json])
func slopes(json: String) -> void: _invoke("slopes", [json])
func matched(amount: int) -> void: _invoke("matched", [amount])
func state(images: float, text: String) -> void: _invoke("state", [images, text])
func unsent(there: bool) -> void: _invoke("unsent", [there])
func ask_revision() -> void: _invoke("ask_revision")
func hint(text: String) -> void: _invoke("hint", [text])
func value(what: String, create_new: Variant) -> void: _invoke("value", [what, create_new])
func height_picked(height: float) -> void: _invoke("height_picked", [height])
func depth(text: String, warns: bool) -> void: _invoke("depth", [text, warns])
func shape(json: String) -> void: _invoke("shape", [json])
func tint_shape(there: bool) -> void: _invoke("tint_shape", [there])
func objects(json: String) -> void: _invoke("objects", [json])
func line(json: String) -> void: _invoke("line", [json])
func coating(shape: String, wide: float, high: float, way: bool) -> void: _invoke("coating", [shape, wide, high, way])
func trace(path: String, wide: float, high: float, kind: String) -> void: _invoke("trace", [path, wide, high, kind])
