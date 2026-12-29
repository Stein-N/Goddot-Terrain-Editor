extends Node3D
## Was in Godot selbst in der Szene steht, etwa Figuren und Haeuser. Hat die App die Modelle mitgeladen, sind sie zu sehen,
## sonst steht dort eine graue Box. Mit dem Stift lassen sie sich bewegen: am Objekt selbst ueber den Boden, an den Achsen
## genau, an den Ringen gedreht. Achsen und Ringe folgen immer der Welt, nicht dem Objekt.

const Achsen := preload("res://addons/terrain_editor/terrain_achsen.gd")
const Szene := preload("res://addons/terrain_editor/terrain_szene.gd")
const FARBE := Color(0.62, 0.64, 0.66)
const FARBE_AN := Color(1.0, 0.85, 0.35)
const RAND := 20.0 ## So weit neben die Karten darf es geschoben werden, wie in terrain_szene.gd.
const HOCH := 500.0 ## So weit hinauf oder hinab.
const GREIFT := 0.35 ## So viele Meter daneben zaehlt noch als getroffen, damit auch Schmales zu fassen ist.
const GREIFT_FERN := 0.02 ## Aus der Ferne mehr, je Meter Abstand.
const RASTE := 0.5 ## Meter
const RASTE_WINKEL := deg_to_rad(15.0)

static var _grau: StandardMaterial3D

## Zeichnet Achsen, Ringe und den Rahmen ueber das Bild.
class Griffe:
	extends Control
	var objekte: Node3D
	func _draw() -> void:
		objekte.male(self)

## Liefert die Bodenhoehe an einem Ort in gemeinsamen Koordinaten.
var hoehe_bei: Callable
var kamera: Camera3D
var skala := 1.0
var griffe := Griffe.new()

## Je Objekt { id, name, lage, box, vorher, knoten, schild }. "vorher" ist die Lage, die Godot kennt.
var liste: Array[Dictionary] = []
var nr := -1 ## Das gewaehlte.
var an := false: set = _schalte ## Ist das Werkzeug dafuer gewaehlt?
var namen := true: set = _setze_namen ## Sollen die Namen ueber den Objekten stehen?
var dreht := false: set = _setze_dreht
var rasten := false

var _griff := {} ## { art } und je nach Art, was beim Anfassen galt.
var _ab := Transform3D.IDENTITY


func _init() -> void:
	griffe.objekte = self
	griffe.set_anchors_preset(Control.PRESET_FULL_RECT)
	griffe.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func material() -> Material:
	if _grau == null:
		_grau = StandardMaterial3D.new()
		_grau.albedo_color = FARBE
		_grau.roughness = 0.9
	return _grau


func setze(neue: Array) -> void:
	for k in get_children():
		k.queue_free()
	liste.clear()
	nr = -1
	_griff = {}
	for o: Variant in neue:
		if not (o is Dictionary and o.get("id") is String and o.get("name") is String and o.get("lage") is Transform3D and o.get("box") is AABB):
			continue
		var knoten := Node3D.new()
		add_child(knoten)
		if o.get("szene") is PackedScene:
			knoten.add_child(o.szene.instantiate())
		else:
			var m := MeshInstance3D.new()
			m.mesh = BoxMesh.new()
			(m.mesh as BoxMesh).size = o.box.size
			m.material_override = material()
			m.position = o.box.get_center()
			knoten.add_child(m)
		var schild := Label3D.new() # Auf einer grossen Karte ist eine Figur sonst nur ein Punkt.
		schild.text = o.name
		schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		schild.fixed_size = true
		schild.no_depth_test = true
		schild.pixel_size = 0.0011
		schild.font_size = 34
		schild.outline_size = 12
		schild.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		add_child(schild)
		liste.append({ id = o.id, name = o.name, lage = o.lage, box = o.box, vorher = o.lage, knoten = knoten, schild = schild, modell = o.get("szene") is PackedScene })
		stelle(liste.size() - 1, o.lage)


## Alle Meshes echter Modelle, damit ihre Shader schon beim Laden entstehen.
func meshes() -> Array[Mesh]:
	var aus: Array[Mesh] = []
	for o in liste:
		for m: MeshInstance3D in o.knoten.find_children("*", "MeshInstance3D", true, false):
			if o.modell and not aus.has(m.mesh):
				aus.append(m.mesh)
	return aus


## Nummer des vordersten Objekts an diesem Strahl, -1 wenn keines.
func bei(start: Vector3, richtung: Vector3) -> int:
	var aus := -1
	var naechste := INF
	for i in liste.size():
		var zurueck: Transform3D = liste[i].lage.affine_inverse()
		var mehr := maxf(GREIFT, start.distance_to(liste[i].lage.origin) * GREIFT_FERN) / maxf(liste[i].lage.basis.get_scale().abs()[Vector3.AXIS_X], 0.001)
		var treffer: Variant = (liste[i].box as AABB).grow(mehr).intersects_ray(zurueck * start, zurueck.basis * richtung)
		if treffer != null:
			var weit := start.distance_to(liste[i].lage * (treffer as Vector3))
			if weit < naechste:
				naechste = weit
				aus = i
	return aus


## Die Namen stehen nur bei diesem Werkzeug da, sonst verdecken sie das Malen.
func _schalte(wert: bool) -> void:
	an = wert
	waehle(-1)
	_zeige_schilder()


func _setze_namen(wert: bool) -> void:
	namen = wert
	_zeige_schilder()


func _zeige_schilder() -> void:
	for o in liste:
		o.schild.visible = an and namen


func _setze_dreht(wert: bool) -> void:
	dreht = wert
	griffe.queue_redraw()


func waehle(neu: int) -> void:
	nr = neu
	_griff = {}
	griffe.queue_redraw()


#region Greifen und Ziehen

## Fasst einen Griff oder ein Objekt an. Liefert false, wenn dort nichts ist. Dann darf der Zeiger die Kamera bewegen.
func greife(maus: Vector2) -> bool:
	_griff = {}
	var start := kamera.project_ray_origin(maus)
	var richtung := kamera.project_ray_normal(maus)
	if nr >= 0:
		_ab = liste[nr].lage
		if dreht:
			var ring := Achsen.ring_treffer(Achsen.ringe(kamera, Transform3D.IDENTITY, _ab.origin, skala), maus, skala * 1.5)
			var beginn := Achsen.winkel(kamera, Transform3D.IDENTITY, _ab.origin, ring, maus) if ring >= 0 else NAN
			if not is_nan(beginn):
				_griff = { art = "ring", achse = ring, davor = beginn, summe = 0.0, wert = 0.0 }
		elif not kamera.is_position_behind(_ab.origin):
			var achse := Achsen.treffer(kamera.unproject_position(_ab.origin), Achsen.spitzen(kamera, Transform3D.IDENTITY, _ab.origin, true, skala), maus, skala * 1.5)
			var beginn := Achsen.weg(kamera, Transform3D.IDENTITY, _ab.origin, achse, maus) if achse >= 0 else NAN
			if not is_nan(beginn):
				_griff = { art = "achse", achse = achse, beginn = beginn, wert = 0.0 }
		if _griff:
			griffe.queue_redraw()
			return true
	waehle(bei(start, richtung))
	if nr < 0:
		return false
	_ab = liste[nr].lage
	if dreht: # Zum Drehen gibt es die Ringe, das Objekt selbst bleibt liegen.
		_griff = { art = "nichts" }
		return true
	var ort := _auf_hoehe(start, richtung)
	_griff = { art = "boden", versatz = Vector2(_ab.origin.x, _ab.origin.z) - ort if ort != Vector2.INF else Vector2.ZERO,
			ueber = _ab.origin.y - hoehe_bei.call(Vector2(_ab.origin.x, _ab.origin.z)) }
	return true


## Ueber den Boden gezogen wird auf der Hoehe, auf der es beim Anfassen stand. Der Boden unter dem Zeiger liegt oft weit dahinter.
func _auf_hoehe(start: Vector3, richtung: Vector3) -> Vector2:
	var p: Variant = Plane(Vector3.UP, _ab.origin.y).intersects_ray(start, richtung)
	return Vector2(p.x, p.z) if p != null else Vector2.INF


func ziehe(maus: Vector2, feld: Rect2) -> void:
	var neu := _ab
	match _griff.get("art", ""):
		"boden":
			var ort := _auf_hoehe(kamera.project_ray_origin(maus), kamera.project_ray_normal(maus))
			if ort == Vector2.INF: # Ueber dem Horizont.
				return
			ort += _griff.versatz
			if rasten:
				ort = ort.snappedf(RASTE)
			ort = ort.clamp(feld.position, feld.end)
			neu.origin = Vector3(ort.x, hoehe_bei.call(ort) + _griff.ueber, ort.y)
		"achse":
			var weg := Achsen.weg(kamera, Transform3D.IDENTITY, _ab.origin, _griff.achse, maus)
			if is_nan(weg):
				return
			_griff.wert = snappedf(weg - _griff.beginn, RASTE) if rasten else weg - _griff.beginn
			neu.origin += Achsen.RICHTUNGEN[_griff.achse] * _griff.wert
			neu.origin = neu.origin.clamp(Vector3(feld.position.x, -HOCH, feld.position.y), Vector3(feld.end.x, HOCH, feld.end.y))
		"ring":
			var hier := Achsen.winkel(kamera, Transform3D.IDENTITY, _ab.origin, _griff.achse, maus)
			if is_nan(hier):
				return
			_griff.summe += wrapf(hier - _griff.davor, -PI, PI) # So geht es auch mehrmals herum.
			_griff.davor = hier
			_griff.wert = snappedf(_griff.summe, RASTE_WINKEL) if rasten else _griff.summe
			neu.basis = Basis(Achsen.RICHTUNGEN[_griff.achse], _griff.wert) * _ab.basis
		_:
			return
	stelle(nr, neu)


## Bricht das Ziehen ab.
func lass_fallen() -> void:
	if _griff:
		stelle(nr, _ab)
	_griff = {}
	griffe.queue_redraw()


## Der Schritt fuer Rueckgaengig, leer, wenn sich nichts bewegt hat.
func lege_ab() -> Dictionary:
	_griff = {}
	griffe.queue_redraw()
	return schritt_nach(liste[nr].lage, _ab)


func schritt_nach(nachher: Transform3D, vorher: Transform3D) -> Dictionary:
	return {} if Szene.gleich(vorher, nachher) else { id = liste[nr].id, vorher = vorher, nachher = nachher }


## Die Lage des gewaehlten, wenn sein tiefster Punkt auf dem Boden steht.
func auf_dem_boden() -> Transform3D:
	var neu: Transform3D = liste[nr].lage
	neu.origin.y += hoehe_bei.call(Vector2(neu.origin.x, neu.origin.z)) - (neu * (liste[nr].box as AABB)).position.y
	return neu

#endregion


func stelle(i: int, lage: Transform3D) -> void:
	var o := liste[i]
	o.lage = lage
	o.knoten.transform = lage
	var umriss := lage * (o.box as AABB)
	o.schild.position = Vector3(umriss.get_center().x, umriss.end.y + 0.2, umriss.get_center().z)
	griffe.queue_redraw()


func finde(id: String) -> int:
	return liste.find_custom(func(o: Dictionary) -> bool: return o.id == id)


## Alles, was Godot noch nicht weiss, je { id, vorher, lage }.
func bewegte() -> Array:
	return liste.filter(func(o: Dictionary) -> bool: return not Szene.gleich(o.vorher, o.lage)) \
			.map(func(o: Dictionary) -> Dictionary: return { id = o.id, vorher = o.vorher, lage = o.lage })


## So steht es jetzt in Godot.
func bestaetige(gesendete: Array) -> void:
	for g: Dictionary in gesendete:
		var i := finde(g.id)
		if i >= 0:
			liste[i].vorher = g.lage


## Fuer die Statuszeile: wo es steht und wie es gedreht ist, jeweils um oder an X, Y und Z.
func beschreibung() -> String:
	if nr < 0:
		return ""
	var ort: Vector3 = liste[nr].lage.origin
	var grad: Vector3 = (liste[nr].lage.basis as Basis).orthonormalized().get_euler() * 180.0 / PI
	return ("%.2f / %.2f / %.2f m · %d° / %d° / %d°" % [ort.x, ort.y, ort.z, roundi(grad.x), roundi(grad.y), roundi(grad.z)]).replace(".", ",")


func male(flaeche: Control) -> void:
	if not an or not visible or nr < 0 or kamera == null:
		return
	var o := liste[nr]
	_male_rahmen(flaeche, o)
	var ort: Vector3 = o.lage.origin
	if kamera.is_position_behind(ort):
		return
	var mitte := kamera.unproject_position(ort)
	var aktiv: int = _griff.get("achse", -1)
	if dreht:
		Achsen.zeichne_ringe(flaeche, Achsen.ringe(kamera, Transform3D.IDENTITY, ort, skala), aktiv, skala)
	else:
		Achsen.zeichne(flaeche, mitte, Achsen.spitzen(kamera, Transform3D.IDENTITY, ort, true, skala), aktiv, skala)
	if aktiv < 0:
		return
	var text: String = ("%s %+.2f m" % [Achsen.NAMEN[aktiv], _griff.wert] if _griff.art == "achse" else "%s %+d°" % [Achsen.NAMEN[aktiv], roundi(rad_to_deg(_griff.wert))]).replace(".", ",")
	var schrift := flaeche.get_theme_default_font()
	var hoch := int(16 * skala)
	var platz := mitte + Vector2(-schrift.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch).x * 0.5, (Achsen.LAENGE + 35.0) * skala)
	flaeche.draw_string_outline(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch, int(5 * skala), Color(0, 0, 0, 0.75))
	flaeche.draw_string(schrift, platz, text, HORIZONTAL_ALIGNMENT_LEFT, -1, hoch, Color.WHITE)


## Die zwoelf Kanten der Box um das gewaehlte Objekt.
func _male_rahmen(flaeche: Control, o: Dictionary) -> void:
	for i in 8:
		for bit: int in [1, 2, 4]:
			if i & bit:
				continue
			var a: Vector3 = o.lage * _ecke(o.box, i)
			var b: Vector3 = o.lage * _ecke(o.box, i | bit)
			if not kamera.is_position_behind(a) and not kamera.is_position_behind(b):
				flaeche.draw_line(kamera.unproject_position(a), kamera.unproject_position(b), FARBE_AN, 2.0 * skala, true)


static func _ecke(box: AABB, i: int) -> Vector3:
	return box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
