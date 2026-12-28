extends Node3D
## Was in Godot selbst in der Szene steht, etwa Figuren und Haeuser, als graue Boxen. Mit dem Stift lassen sie sich
## verschieben. Dabei bleiben sie so hoch ueber dem Boden, wie sie es vorher waren.

const FARBE := Color(0.62, 0.64, 0.66)
const FARBE_AN := Color(1.0, 0.85, 0.35)
const RAND := 20.0 ## So weit neben die Karten darf es geschoben werden, wie in terrain_szene.gd.
const GREIFT := 0.35 ## So viele Meter daneben zaehlt noch als getroffen, damit auch Schmales zu fassen ist.
const GREIFT_FERN := 0.02 ## Aus der Ferne mehr, je Meter Abstand.

static var _grau: StandardMaterial3D
static var _gewaehlt: StandardMaterial3D

## Liefert die Bodenhoehe an einem Ort in gemeinsamen Koordinaten.
var hoehe_bei: Callable

## Je Objekt { id, name, lage, box, vorher, knoten }. "vorher" ist der Ort, den Godot kennt.
var liste: Array[Dictionary] = []
var nr := -1 ## Das gewaehlte.

var _griff := Vector2.ZERO ## Vom Zeiger zum Objekt, damit es beim Anfassen nicht springt.
var _ueber := 0.0
var _ab := Vector3.ZERO


static func materialien() -> Array[Material]:
	if _grau == null:
		_grau = StandardMaterial3D.new()
		_grau.albedo_color = FARBE
		_grau.roughness = 0.9
		_gewaehlt = _grau.duplicate()
		_gewaehlt.albedo_color = FARBE_AN
	return [_grau, _gewaehlt]


func setze(neue: Array) -> void:
	for k in get_children():
		k.queue_free()
	liste.clear()
	nr = -1
	for o: Variant in neue:
		if not (o is Dictionary and o.get("id") is String and o.get("name") is String and o.get("lage") is Transform3D and o.get("box") is AABB):
			continue
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		(m.mesh as BoxMesh).size = o.box.size
		m.material_override = materialien()[0]
		m.transform = o.lage * Transform3D(Basis.IDENTITY, o.box.get_center())
		add_child(m)
		var schild := Label3D.new() # Auf einer grossen Karte ist eine Figur sonst nur ein Punkt.
		schild.text = o.name
		schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		schild.fixed_size = true
		schild.no_depth_test = true
		schild.pixel_size = 0.0011
		schild.font_size = 34
		schild.outline_size = 12
		schild.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		schild.position.y = o.box.size.y * 0.5 + 0.2
		m.add_child(schild)
		liste.append({ id = o.id, name = o.name, lage = o.lage, box = o.box, vorher = o.lage.origin, knoten = m })


## Nummer der vordersten Box an diesem Strahl, -1 wenn keine.
func bei(start: Vector3, richtung: Vector3) -> int:
	var aus := -1
	var naechste := INF
	for i in liste.size():
		var zurueck: Transform3D = liste[i].lage.affine_inverse()
		var mehr := maxf(GREIFT, start.distance_to(liste[i].lage.origin) * GREIFT_FERN) / maxf(liste[i].lage.basis.get_scale().x, 0.001)
		var treffer: Variant = (liste[i].box as AABB).grow(mehr).intersects_ray(zurueck * start, zurueck.basis * richtung)
		if treffer != null:
			var weit := start.distance_to(liste[i].lage * (treffer as Vector3))
			if weit < naechste:
				naechste = weit
				aus = i
	return aus


## Die Namen stehen nur beim Verschieben da, sonst verdecken sie das Malen.
func zeige_schilder(an: bool) -> void:
	for o in liste:
		o.knoten.get_child(0).visible = an


func waehle(neu: int) -> void:
	nr = neu
	for i in liste.size():
		liste[i].knoten.material_override = materialien()[int(i == nr)]


func greife(start: Vector3, richtung: Vector3) -> void:
	_ab = liste[nr].lage.origin
	var ort := _auf_hoehe(start, richtung)
	_griff = Vector2(_ab.x, _ab.z) - ort if ort != Vector2.INF else Vector2.ZERO
	_ueber = _ab.y - hoehe_bei.call(Vector2(_ab.x, _ab.z))


## Gezogen wird auf der Hoehe, auf der es beim Anfassen stand. Der Boden unter dem Zeiger liegt oft weit dahinter.
func _auf_hoehe(start: Vector3, richtung: Vector3) -> Vector2:
	var p: Variant = Plane(Vector3.UP, _ab.y).intersects_ray(start, richtung)
	return Vector2(p.x, p.z) if p != null else Vector2.INF


func ziehe(start: Vector3, richtung: Vector3, feld: Rect2) -> void:
	var ort := _auf_hoehe(start, richtung)
	if ort == Vector2.INF: # Ueber dem Horizont.
		return
	var p := (ort + _griff).clamp(feld.position, feld.end)
	stelle(nr, Vector3(p.x, hoehe_bei.call(p) + _ueber, p.y))


## Bricht das Ziehen ab.
func lass_fallen() -> void:
	stelle(nr, _ab)


## Der Schritt fuer Rueckgaengig, leer, wenn es am Platz geblieben ist.
func lege_ab() -> Dictionary:
	var hier: Vector3 = liste[nr].lage.origin
	return {} if hier.distance_to(_ab) < 0.01 else { id = liste[nr].id, vorher = _ab, nachher = hier }


func stelle(i: int, ort: Vector3) -> void:
	var o := liste[i]
	o.lage.origin = ort
	o.knoten.transform = o.lage * Transform3D(Basis.IDENTITY, o.box.get_center())


func finde(id: String) -> int:
	return liste.find_custom(func(o: Dictionary) -> bool: return o.id == id)


## Alles, was Godot noch nicht weiss, je { id, vorher, ort }.
func verschobene() -> Array:
	return liste.filter(func(o: Dictionary) -> bool: return o.vorher.distance_to(o.lage.origin) > 0.001) \
			.map(func(o: Dictionary) -> Dictionary: return { id = o.id, vorher = o.vorher, ort = o.lage.origin })


## Diese Plaetze sind in Godot angekommen.
func bestaetige(gesendete: Array) -> void:
	for g: Dictionary in gesendete:
		var i := finde(g.id)
		if i >= 0:
			liste[i].vorher = g.ort
