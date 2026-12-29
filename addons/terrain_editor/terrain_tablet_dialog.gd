@tool
extends AcceptDialog
## Shows the QR code for the tablet. Closing it leaves the server running, its own button stops it.

const Tablet := preload("terrain_tablet.gd")
const Server := preload("terrain_server.gd")

var _tablet: Tablet
var _heading := Label.new()
var _image := TextureRect.new()
var _nets := OptionButton.new()
var _address := LineEdit.new()
var _state := Label.new()


func _init(tablet: Tablet) -> void:
	_tablet = tablet
	title = "Edit on tablet"
	exclusive = false
	ok_button_text = "Close"
	var end_point := add_button("Stop server", true)
	end_point.tooltip_text = "After that the tablet can no longer reach the map. Anything not yet sent stays on the tablet."
	end_point.pressed.connect(func() -> void:
		_tablet.finish()
		hide())


func _ready() -> void:
	var scaling := EditorInterface.get_editor_scale()
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(8 * scaling))
	add_child(column)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_heading)
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.custom_minimum_size = Vector2.ONE * 260 * scaling
	column.add_child(_image)
	_nets.tooltip_text = "This computer has several network addresses. If one does not work, use the next one."
	_nets.item_selected.connect(func(_i: int) -> void: _show_address())
	column.add_child(_nets)
	_address.editable = false
	_address.select_all_on_focus = true
	column.add_child(_address)
	for l: Label in [_state, Label.new()]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 400 * scaling
		column.add_child(l)
	(column.get_child(-1) as Label).text = "Scan the code with the tablet's camera or in the iPad app. The tablet must be on the same Wi-Fi. If Windows asks about network access, allow it for private networks. Anyone who knows the code can change the map while the server is running."
	(column.get_child(-1) as Label).modulate.a = 0.7
	_tablet.status_changed.connect(_show_state)


## Rebuild and open.
func open_up() -> void:
	_nets.clear()
	for ip in Server.addresses():
		_nets.add_item(ip)
	_nets.visible = _nets.item_count > 1
	_show_address()
	_show_state()
	if visible:
		grab_focus()
	else:
		popup_centered() # Not exclusive, so that work in Godot can continue.


func _show_address() -> void:
	var there := _nets.item_count > 0
	_image.visible = there
	_address.visible = there
	if there:
		_address.text = _tablet.address(_nets.get_item_text(maxi(_nets.selected, 0)))
		_image.texture = ImageTexture.create_from_image(Tablet.Qr.image(_address.text))


func _show_state() -> void:
	var t := _tablet.shared_world()
	_heading.text = "Shared: %s" % Tablet.display_name(t) if t else ""
	var included := _tablet.group().size() - 1
	if included > 0:
		_heading.text += " and %s" % ("one neighboring map" if included == 1 else "%d neighboring maps" % included)
	_heading.tooltip_text = "Up to %d connected maps go to the tablet: the selected one and the closest ones around it." % Tablet.Package.MAX_COUNT
	_heading.mouse_filter = Control.MOUSE_FILTER_PASS
	_state.text = _tablet.latest if _nets.item_count else "This computer is not connected to any network."
