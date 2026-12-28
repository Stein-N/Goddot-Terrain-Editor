@tool
extends AcceptDialog
## Zeigt den QR-Code fuer das Tablet. Schliessen laesst den Server weiterlaufen, beenden tut ihn der eigene Knopf.

const Tablet := preload("terrain_tablet.gd")
const Server := preload("terrain_server.gd")

var _tablet: Tablet
var _titel := Label.new()
var _bild := TextureRect.new()
var _netze := OptionButton.new()
var _adresse := LineEdit.new()
var _stand := Label.new()


func _init(tablet: Tablet) -> void:
	_tablet = tablet
	title = "Auf dem Tablet bearbeiten"
	exclusive = false
	ok_button_text = "Schließen"
	var ende := add_button("Server beenden", true)
	ende.tooltip_text = "Danach kommt das Tablet nicht mehr an die Karte. Was dort noch nicht gesendet ist, bleibt auf dem Tablet."
	ende.pressed.connect(func() -> void:
		_tablet.beende()
		hide())


func _ready() -> void:
	var skala := EditorInterface.get_editor_scale()
	var spalte := VBoxContainer.new()
	spalte.add_theme_constant_override(&"separation", int(8 * skala))
	add_child(spalte)
	_titel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spalte.add_child(_titel)
	_bild.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bild.custom_minimum_size = Vector2.ONE * 260 * skala
	spalte.add_child(_bild)
	_netze.tooltip_text = "Dieser Computer hat mehrere Netzwerkadressen. Klappt eine nicht, nimm die nächste."
	_netze.item_selected.connect(func(_i: int) -> void: _zeige_adresse())
	spalte.add_child(_netze)
	_adresse.editable = false
	_adresse.select_all_on_focus = true
	spalte.add_child(_adresse)
	for l: Label in [_stand, Label.new()]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 400 * skala
		spalte.add_child(l)
	(spalte.get_child(-1) as Label).text = "Scanne den Code mit der Kamera des Tablets oder in der App für das iPad. Das Tablet muss im selben WLAN sein. Fragt Windows nach dem Netzwerkzugriff, erlaube ihn für private Netzwerke. Wer den Code kennt, kann die Karte ändern, solange der Server läuft."
	(spalte.get_child(-1) as Label).modulate.a = 0.7
	_tablet.zustand_geaendert.connect(_zeige_stand)


## Neu aufbauen und oeffnen.
func oeffne() -> void:
	_netze.clear()
	for ip in Server.adressen():
		_netze.add_item(ip)
	_netze.visible = _netze.item_count > 1
	_zeige_adresse()
	_zeige_stand()
	if visible:
		grab_focus()
	else:
		popup_centered() # Nicht exklusiv, damit sich in Godot weiterarbeiten laesst.


func _zeige_adresse() -> void:
	var da := _netze.item_count > 0
	_bild.visible = da
	_adresse.visible = da
	if da:
		_adresse.text = _tablet.adresse(_netze.get_item_text(maxi(_netze.selected, 0)))
		_bild.texture = ImageTexture.create_from_image(Tablet.Qr.bild(_adresse.text))


func _zeige_stand() -> void:
	var t := _tablet.geteilt()
	_titel.text = "Freigegeben: %s" % Tablet.anzeigename(t) if t else ""
	var dabei := _tablet.gruppe().size() - 1
	if dabei > 0:
		_titel.text += " und %s" % ("eine Nachbarkarte" if dabei == 1 else "%d Nachbarkarten" % dabei)
	_titel.tooltip_text = "Auf das Tablet kommen bis zu %d zusammenhängende Karten, die markierte und die nächsten um sie herum." % Tablet.Paket.HOECHSTENS
	_titel.mouse_filter = Control.MOUSE_FILTER_PASS
	_stand.text = _tablet.letzte if _netze.item_count else "Dieser Computer ist mit keinem Netzwerk verbunden."
