extends RefCounted
## The tools, their buttons and presets. Their settings are in terrain_options.gd.

const Brush := preload("terrain_brush.gd")
const W := Brush.Tool
const K := TerrainObjectType.Category

## Tool -> [name, icon, diameter in m, strength in %]. 0: no slider.
const TOOLS := {
	W.SELECTION: ["Select", "selection", 0.0, 0.0],
	W.ERASER: ["Eraser", "eraser", 4.0, 0.0],
	W.LINE: ["Edit line", "line", 0.0, 0.0],
	W.CONNECT: ["Connect maps", "connection", 0.0, 0.0],
	W.RAISE: ["Raise", "higher", 8.0, 40.0],
	W.LOWER: ["Lower", "lower", 8.0, 40.0],
	W.FLATTEN: ["Flatten", "flattening", 8.0, 100.0],
	W.PLATEAU: ["Plateau", "plateau", 8.0, 0.0],
	W.SMOOTH: ["Smooth", "smoothing", 8.0, 50.0],
	W.SHORE: ["Smooth shore", "shore", 8.0, 100.0],
	W.RAMP: ["Ramp", "ramp", 4.0, 0.0],
	W.SLOPE: ["Slope", "slope", 6.0, 50.0],
	W.GROUND: ["Paint", "ground", 5.0, 100.0],
	W.TINT: ["Tint", "tint", 8.0, 50.0],
	W.SLOPE_TEXTURE: ["Slope texture", "slope_texture", 0.0, 0.0],
	W.ROAD: ["Road", "road", 3.0, 0.0],
	W.RIVER: ["River", "river", 5.0, 0.0],
	W.LAKE: ["Lake", "lake", 10.0, 0.0],
	W.SEA: ["Sea", "sea", 30.0, 0.0],
	W.WALL: ["Walls", "wall", 0.0, 0.0],
	W.HEDGE: ["Hedges", "row", 0.0, 0.0],
	W.JETTY: ["Jetties", "jetty", 0.0, 0.0],
	W.BRIDGE: ["Bridges", "bridge", 0.0, 0.0],
	W.TREE: ["Trees", "tree", 0.0, 0.0],
	W.BUSH: ["Bushes", "bush", 0.0, 0.0],
	W.PLANT: ["Flowers", "plant", 0.0, 0.0],
	W.OBJECT: ["Objects", "item", 0.0, 0.0],
	W.FOLIAGE: ["Foliage", "foliage", 8.0, 60.0],
	W.GRASS: ["Grass", "grass", 4.0, 0.0],
	W.DECAL: ["Decals", "decal", 1.2, 0.0],
}
## Group -> its buttons. A button that stands for several tools lets you switch between them in its options.
const BUTTONS := {
	"Edit": [[W.SELECTION], [W.ERASER], [W.LINE], [W.CONNECT]],
	"Terrain": [[W.RAISE, W.LOWER], [W.FLATTEN, W.PLATEAU], [W.SMOOTH, W.SHORE], [W.RAMP], [W.SLOPE]],
	"Ground": [[W.GROUND, W.TINT], [W.SLOPE_TEXTURE], [W.ROAD]],
	"Water": [[W.RIVER], [W.LAKE, W.SEA]],
	"Build & plant": [BUILT, PLACED, [W.FOLIAGE], [W.GRASS], [W.DECAL]],
}
## Names of the buttons for several tools, by their first one. Without an entry they are called like it.
const NAMES := { W.RAISE: "Height", W.FLATTEN: "Level", W.LAKE: "Lake & sea", W.WALL: "Build", W.TREE: "Place" }

const BUILT := [W.WALL, W.HEDGE, W.JETTY, W.BRIDGE] ## Drawn as a row whose pieces join.
const PLACED := [W.TREE, W.BUSH, W.PLANT, W.OBJECT] ## Placed one by one, as a row with gaps or spread with the brush.
const WITH_CORNERS := [W.RAISE, W.LOWER, W.FLATTEN, W.PLATEAU, W.GROUND, W.GRASS, W.ERASER, W.LAKE, W.SEA, W.FOLIAGE, W.TINT] ## Round or square.
const WITH_SMOOTHING := [W.RAISE, W.LOWER, W.SMOOTH, W.FLATTEN, W.PLATEAU, W.LAKE, W.SEA, W.SLOPE] ## Smooth while Ctrl is held.
## Smallest and largest diameter in meters where it is not 0.1 to 40.
const SIZES := { W.RAMP: [0.5, 40.0], W.SHORE: [1.0, 40.0], W.RIVER: [1.0, 40.0], W.LAKE: [1.0, 40.0], W.SEA: [1.0, 60.0], W.DECAL: [0.1, 10.0] }
const STAMP_SIZE := 100.0 ## A single stamp may be larger, applied continuously it would stutter.

const SURFACES := { 1: "Dirt track", 5: "Paving", 6: "Asphalt", 7: "Gravel", 2: "Sand" } ## Included grounds for roads.
const TONES := { "Light": Color(0.80, 0.84, 0.62), "Dark": Color(0.13, 0.20, 0.10), "Dry": Color(0.72, 0.62, 0.30), "Autumn": Color(0.70, 0.40, 0.16), "Moss": Color(0.28, 0.42, 0.14), "Snow": Color(0.93, 0.96, 1.0) }
## Blades per tuft, height in m, width in cm, tufts per square meter.
const GRASS := { "Lawn": [24.0, 0.15, 2.0, 8.0], "Meadow": [16.0, 0.4, 4.0, 5.0], "Tall": [TerrainData.GRASS_BLADES, TerrainData.GRASS_HEIGHT, TerrainData.GRASS_WIDTH, TerrainData.GRASS_TUFT] }


## All tools behind the same button.
static func button_of(w: int) -> Array:
	for group: Array in BUTTONS.values():
		for tools: Array in group:
			if w in tools:
				return tools
	return [w]


static func button_name(tools: Array) -> String:
	return NAMES.get(tools[0], TOOLS[tools[0]][0])


static func size_range(w: int) -> Array:
	return SIZES.get(w, [0.1, 40.0])


## The tool that lists this type.
static func tool_of(type: TerrainObjectType) -> Brush.Tool:
	match type.group():
		K.WALL: return W.WALL
		K.JETTY: return W.JETTY
		K.BRIDGE: return W.BRIDGE
	if type.kind == TerrainObjectType.Kind.CHAIN:
		return W.HEDGE
	return { K.TREE: W.TREE, K.BUSH: W.BUSH, K.PLANT: W.PLANT }.get(type.group(), W.OBJECT)


