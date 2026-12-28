@tool
@icon("icons/verbinder.svg")
class_name TerrainVerbinder
extends Node3D
## Anschluss fuer Strassen, Mauern und andere Linien des Terrains. Als Kind an ein Haus oder Tor haengen, der Pfeil zeigt,
## wohin die Linie weggeht. Im Editor rastet sie hier ein und zieht nach, wenn das Objekt bewegt wird. Im Spiel tut er nichts.

enum Art { STRASSE = 1, MAUER = 2, HECKE = 4, STEG = 8, BRUECKE = 16, SONSTIGE = 32 }

## Was hier andocken darf.
@export_flags("Straße:1", "Mauer und Zaun:2", "Hecke:4", "Steg:8", "Brücke:16", "Sonstige Reihen:32") var verbindet := Art.STRASSE | Art.MAUER: set = _setze_verbindet
## So nah muss das Ende einer Linie kommen, damit es einrastet.
@export_range(0.5, 10.0, 0.5, "suffix:m") var reichweite := 2.0

const FARBE := Color(1.0, 0.85, 0.3)
const FARBE_AN := Color(0.45, 1.0, 0.45)

const GRUPPE := &"_terrain_verbinder"

## Bekommt jeden Verbinder, der sich bewegt hat, und seine Lage davor. Das Plugin traegt sich hier ein.
static var beobachter: Callable

var _pfeil: MeshInstance3D
var _zuletzt: Transform3D


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		return
	add_to_group(GRUPPE)
	_zuletzt = global_transform
	set_notify_transform(true)
	if _pfeil == null:
		_pfeil = MeshInstance3D.new()
		_pfeil.mesh = _baue_pfeil()
		_pfeil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.albedo_color = FARBE
		_pfeil.material_override = m
		add_child(_pfeil, false, INTERNAL_MODE_BACK)


func _notification(was: int) -> void:
	# Die Meldung kommt auch, wenn die Szene nur geoeffnet wird.
	if was == NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree() and not global_transform.is_equal_approx(_zuletzt):
		var davor := _zuletzt
		_zuletzt = global_transform
		if beobachter.is_valid():
			beobachter.call(self, davor)


## Faerbt den Pfeil, solange eine Linie hier einrastet.
func leuchte(an: bool) -> void:
	if _pfeil:
		(_pfeil.material_override as StandardMaterial3D).albedo_color = FARBE_AN if an else FARBE


## Welche Art eine Linie oder ein Typ hier ist. "typ" null steht fuer eine Strasse.
static func art_von(typ: TerrainObjektTyp) -> Art:
	if typ == null:
		return Art.STRASSE
	match typ.gruppe():
		TerrainObjektTyp.Kategorie.MAUER: return Art.MAUER
		TerrainObjektTyp.Kategorie.BUSCH: return Art.HECKE
		TerrainObjektTyp.Kategorie.STEG: return Art.STEG
		TerrainObjektTyp.Kategorie.BRUECKE: return Art.BRUECKE
	return Art.SONSTIGE


## Lage auf einer Karte: { ort, richtung, hoehe }. "richtung" ist null, wenn der Pfeil senkrecht steht.
func lage_auf(terrain: Node3D) -> Dictionary:
	return lage_von(global_transform, terrain)


static func lage_von(lage: Transform3D, terrain: Node3D) -> Dictionary:
	var um := terrain.global_transform.affine_inverse() * lage
	var vorn := Vector2(-um.basis.z.x, -um.basis.z.z)
	return { ort = Vector2(um.origin.x, um.origin.z), richtung = vorn.normalized() if vorn.length() > 0.2 * um.basis.z.length() else Vector2.ZERO, hoehe = um.origin.y }


func _setze_verbindet(w: int) -> void:
	verbindet = w
	update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	return ["Unter „Verbindet“ ist nichts angehakt, hier dockt also nichts an."] if verbindet == 0 else PackedStringArray()


## Flacher Pfeil auf dem Boden, 1,2 m lang.
static func _baue_pfeil() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector2 in [Vector2(-0.12, 0.0), Vector2(0.12, 0.0), Vector2(0.12, -0.7), Vector2(-0.12, 0.0), Vector2(0.12, -0.7), Vector2(-0.12, -0.7), Vector2(-0.35, -0.7), Vector2(0.35, -0.7), Vector2(0.0, -1.2)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, 0.05, p.y))
	for i in 12: # Runder Fuss genau an der Stelle, an der die Linie ansetzt.
		for w: float in [-1.0, i * TAU / 12.0, (i + 1) * TAU / 12.0]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(w) * 0.22, 0.05, sin(w) * 0.22) if w >= 0.0 else Vector3(0, 0.05, 0))
	return st.commit()
