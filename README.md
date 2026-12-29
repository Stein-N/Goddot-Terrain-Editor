# Goddot Terrain Editor

A lightweight Godot add-on for painting game worlds for 3D role-playing games: terrain, roads, rivers, lakes, sea, hedges, fences, trees, flower meadows, grass, jetties, bridges, towns and routes with their own music, and spawn zones for visible monsters. Pure GDScript, tested with Godot 4.8.

## Try it out

Open this project in Godot and press F5. To paint, open `example/example.tscn` and click the `TerrainWorld` node. `example/coast.tscn` shows sea, beach and a river mouth. `example/showcase.tscn` shows all tools on two connected maps; start that one with F6.

## Installing

1. Download the file `godot_terrain_editor.zip` from the [release page](https://github.com/Stein-N/Goddot-Terrain-Editor/releases/latest).
2. Unpack the ZIP into the project folder that contains your `project.godot`. You will then have `addons/terrain_editor/` there.
3. Open the project in Godot and enable the **Goddot Terrain Editor** under *Project → Project Settings → Plugins*.
4. Add the **TerrainWorld** node to a 3D scene. The toolbar appears on the left.

## Updating

At the very bottom of the toolbar you find **Version … · Check for updates**. GitHub is only asked when you click it; the add-on never goes online by itself. The only other time it uses the internet is once per version, if you use [the tablet](#drawing-on-the-tablet).

If there is a new version, you first see what has changed and then decide. The package is checked completely before anything is written. After that, open scenes are saved and Godot restarts.

- Only `addons/terrain_editor/` is replaced. Your own changes in that folder are lost.
- The update itself does not touch your maps or anything in `terrain_objects/`.
- Versions up to 2.1.0 used German names for files, classes, functions and properties. After updating from one of them, the add-on offers to convert your project once Godot has restarted. It renames `terrain_objekte/` and the `…_karte.res` files, adjusts scenes, types, maps, your scripts and `terrain_assets.cfg` to the new names, and first saves a copy of every file it touches in `.godot/terrain_editor_update/before_english/`. Until then, the old maps and scenes cannot be opened. If your own scripts use the same names as the add-on did, it leaves those places alone and lists them for you.
- If writing fails, the add-on restores the old version. The latest backup is in `.godot/terrain_editor_update/backup/`.

You can also update by hand: close Godot, delete the folder `addons/terrain_editor/` and unpack the new ZIP.

## Tools

| Tool | What it does | With Shift |
| --- | --- | --- |
| Raise / Lower | Raise or lower the ground for as long as you hold the mouse button. With a shape, also entire mountains with one click | the other way round |
| Smooth | Soften hills and edges. Also works with **Ctrl** in the other height brushes | |
| Flatten | Bring everything to the height of the first click or to a fixed height | |
| Plateau | Exactly one step up, with a steep edge. It is smoothed when you release | one step down |
| Ramp | Drag from bottom to top | |
| Slope | Draw ledges into slopes, bulge, steepen or fissure them | niche, push in, soften |
| Paint | Meadow, dirt, sand, rock, forest floor, paving, asphalt, gravel, on slopes too | back to meadow, on slopes to rock |
| Slope texture | Choose a slope and give all of it one texture | |
| Road | Drag a path; the ground below is flattened. **Irregular** makes the edge vary like a well-trodden path | |
| Walls | Walls and fences as a line or curve | |
| Lake | Paint water; the basin forms by itself. Start inside the water to enlarge the lake. As a **Pond** with steep rock walls and a dark bed | fill in |
| River | Drag its course; the water flows to the lower end and runs into lakes. Steep drops turn into a waterfall | |
| Sea | Like Lake, with a wide sandy beach. All parts of a map have the same water level | fill in |
| Smooth shore | Round hard corners, spikes and notches on the shores of rivers, lakes and the sea, for example at a mouth. Also works with **Ctrl** in Lake and Sea | |
| Jetties | Drag from the shore onto the water. The jetty sits just above the water, and on the ground on land | |
| Bridges | Drag from one bank to the other. The bridge spans between both ends | |
| Trees | Places single trees exactly at the mouse, with preview, size and rotation | remove the nearest tree |
| Bushes / Flowers | A click places one, dragging a row. Hedges are listed with the bushes | |
| Scatter | Spread individual larger things such as stones and bushes loosely; selecting several mixes them. Separate types for slopes | remove the selected ones |
| Foliage | Dense growth: flower meadow, short grass, ferns, seagrass | remove the selected ones |
| Grass | Grass from short lawn to tall meadow, with adjustable density, height and blade width. It sways in the wind and bends away from the character | remove |
| Decals | Stick moss, cracks, leaves, puddles, tracks and your own images onto ground, rocks, walls and models | remove |
| Tint | Make the ground lighter, darker or colorful | back to the normal color |
| Objects | Stones and anything that doesn't fit elsewhere, such as lanterns | |
| Area | Mark towns, routes and events, for example for music | remove the selected one |
| Spawn zone | Paint where monsters visibly roam | remove |
| Connect maps | Join two maps seamlessly | |
| Edit line | Move, change, connect or delete rivers, roads, walls, hedges, jetties and bridges afterwards | |
| Eraser | Removes plants, fences and grass, and roads too if you like | |

- **Ctrl + mouse wheel** changes the brush size, **Ctrl + Shift + mouse wheel** rotates the brush shape.
- The bottom of the 3D view shows the height and steepness under the mouse and, while you paint, the difference from the spot where you started.
- **Contour lines** at the very bottom of the toolbar draws lines of equal height on the ground, every fifth one stronger. They are not visible in the game.
- Each slider shows its value next to it. Click it, type a number and press **Enter**. **Esc** cancels.
- **Ctrl** with Raise, Lower, Flatten, Plateau and Slope: smooth for as long as you paint. The size of the selected tool and the strength of *Smooth* apply. Press Ctrl before you click; the circle then turns blue.
- **Ctrl** while dragging lines: straight line. **Ctrl + Shift**: in 45° steps.
- **Ctrl + Z** undoes any stroke.
- With **Select** you click in the scene as usual again.
- Rock on a slope means: too steep, from 45°. This matches the default of `CharacterBody3D`.

## Brush or area

Most tools have **Tool: Brush / Area** in their options, with **Shape: Round / Square** below it.

- **Brush** paints for as long as you hold the mouse button.
- **Area** is dragged from one corner to the other with the mouse button held down. When you release, it is done all at once. *Round* gives a circle or an ellipse, *Square* a rectangle. **Ctrl** while dragging makes the sides equally long, **Esc** cancels. The bottom of the view shows its current size.
- **Shift** when you start reverses the tool, just like with the brush.
- For *Raise* and *Lower* you set by how many meters the area changes. *Edge* determines how widely it fades out at the outside; 0 gives a hard edge.

This works with Raise, Lower, Smooth, Flatten, Plateau, Paint, Tint, Grass, Foliage, Scatter, Eraser, Lake, Sea, Area and Spawn zone. Areas are always parallel to the edge of the map.

## Roads with a hard edge

Normally a road and the ground beside it blend into each other: grass grows into the joints, and single stones lie in the grass. With **Hard edge** in the options of *Road* it ends exactly at its edge or curb instead. Existing roads get it with [**Edit line**](#editing-lines-afterwards).

Such a road is also protected, so that it does not get dents:

- Other grounds, tall grass and foliage stop at its edge, with *Brush* and *Area*. The eraser leaves it alone as well.
- Raise, Lower, Smooth, Flatten, Plateau, Slope and Ramp do not change its height. The ground beside it runs out over about one meter.
- Lakes and the sea end at the road. A river drawn later continues on the other side, the road crosses it like a dam.
- Other roads that cross it disappear underneath. Joined at a [junction](#junctions-and-merging-lines), two roads with the same surface become one, without an edge in between.
- *Tint* and *Decals* still work on it, for dirt and tracks.

To move, change or delete it, use **Edit line**. Maps without such roads are drawn exactly as fast as before.

## Rings and rectangles that stay empty inside

River, Road, Walls, Jetties, Bushes, Flowers and Objects have **Draw: Line / Outline** in their options. *Outline* drags out a closed shape whose inside stays as it is, for example a hedge around a garden or a river around a castle.

- Hold the mouse button, drag from one corner to the opposite one and release. *Round* gives a circle or an ellipse, *Square* a rectangle. **Ctrl** makes the sides equally long, **Esc** cancels. Each side has to be at least 2 m long.
- Hedges, walls and fences close without a gap, and in a rectangle a piece starts exactly at each corner.
- On level ground the water of a river circles. On a slope it starts at the highest place and flows down on both sides, with waterfalls where it is steep. Other rivers can flow into the ring or out of it.
- Rivers and hedges drawn by hand that end where they started close as well.

With [**Edit line**](#editing-lines-afterwards) the shape can later be moved and made larger or smaller. Single bushes, flowers and objects are the exception, they do not form a line.

## Stamping mountains and hills

*Raise* and *Lower* come with 16 ready-made shapes: hills, mountains, peaks, ridges, a ring wall and entire mountain massifs.

- **As stamp** places the shape exactly once per click, at the height you set and up to 100 m wide. When raising, a preview shows you the result beforehand. Without the check mark, the shape grows for as long as you hold the mouse button.
- **Rotation** and **Rotate differently each time** keep mountains from looking alike.
- **+ Custom image …** takes a grayscale image: white raises the most, black not at all. It fades out toward the edge by itself; of wide images only the center counts. EXR images give the finest results, PNG only has 256 height levels. Your own images stay in the selection until you close the editor.
- The terrain has one height point every 50 cm. Fine ridges therefore only show well from a size of about 20 m.

## Filling hollows and leveling

- **Only fill hollows** under *Raise* only raises what is lower than the spot where you start. Ditches and holes fill up to that height, everything else stays as it is.
- **Only wear down bumps** under *Lower* is the counterpart. **Shift** switches between the two.
- **Fixed height** under *Flatten* brings separate areas to exactly the same height. Set a value, or click **Pick height** and then a spot in the terrain.

## Shaping and planting slopes

**Slope** has four forms:

- **Ledge** draws a level ledge into the slope that you can stand on. It stays at the height where you start, even if the mouse wanders while you drag. With **Shift** you dig a niche into the slope instead. All around, it runs out softly into the slope; *Transition* sets how widely. On high walls it automatically becomes up to twice as wide. *Uneven* makes the edge irregular like natural rock.
- **Bulge** pushes the slope outward for as long as you hold the mouse button, or inward with **Shift**. Its foot and top edge stay at the same height. One stroke pushes by a little over half the brush radius at most; start again for more.
- **Steepen** turns a gentle slope into a wall. Start in the middle of the slope; the brush should reach from top to bottom.
- **Fissure** gives smooth walls ribs and gullies.

On level ground the four forms change nothing. Real overhangs that you can walk under are not possible with this terrain, see *Limitations*.

You apply **textures for slopes** with **Slope texture** under *Ground*. Each slope consists entirely of one texture:

1. Click the slope in the terrain or choose it from the list. The list shows the largest first, with compass direction and height. The selected one is outlined.
2. Click the texture. The entire slope changes at once. Rock face, Layered rock, Slate, Mossy rock, Limestone, Earth bank, Ice wall and Rubble stone are included.

- **What counts as a slope:** connected ground that shows as rock because it is steep or because you painted *Rock* on it with **Paint**. If you extend it later, the new part gets the same texture.
- **Fine details:** With **Paint** you paint dirt, forest floor, meadow or any other ground directly onto the rock, and with **Tint** you color it. A lower *Strength* only covers partly. **Shift** exposes the rock again.
- **For all slopes:** Choose a texture and click **Use as default for all slopes**. It applies to every slope without its own texture, on all maps with the same look.
- **Your own:** **+ Custom texture …** turns a tileable texture into a rock face, with name, tile size and relief. 24 are possible.
- **Replacing:** Each included texture can also be replaced under **Texture**; the trash can next to it brings the original back.
- **Relief:** The slider sets normal map and parallax for each texture; 0 is smooth.

If a slope in an older map had several textures, it is marked *mixed*. It stays that way until you give it a new one. In the game, `terrain.rock_at(pos)` returns the name, for example `"Rock face"`, which is useful for footstep sounds. The rock face is also the ground *Rock*: whatever you change on one of them applies to the other as well.

**Plants for slopes** are in **Scatter** under *For slopes*: Slope pine, Crooked broadleaf tree, Slope bush, Slope fern, Ivy and Cushion flowers. They grow out of the wall from a steepness of about 37°, while all other types only grow on flatter ground. If you select both, one stroke plants wall and meadow at the same time. If you reshape the slope later, they move along. You place single ones with a click using **Trees**, **Bushes** or **Flowers**.

**+ Custom type for slopes …** takes your own models. The [spec sheet](addons/terrain_editor/MODELS.md) explains how they must be oriented.

## Editing lines afterwards

With **Edit line** the 3D view shows all rivers, roads, walls, fences, hedges, jetties and bridges as colored lines:

- **Clicking** selects a line. Its settings then appear on the left, for example width, depth or surface.
- **Dragging a point** moves it. **Dragging on the line** adds a new point.
- **Clicking a point** shows three axes for precise movement. **X** (red) and **Z** (blue) only move it in that direction, **Y** (green) raises or lowers it. Its current position is shown next to the point. With **Ctrl** it snaps in steps of 0.5 m.
- **Delete** removes the selected point, or the whole line if no point is selected. **Esc** clears the selection.
- **Connect to another river …**, **Connect to another wall …** and so on turn two lines of the same kind into one. Then click the second line; a green preview shows the result beforehand. The two ends closest to each other are joined, and a gap between them is filled. The line you selected first determines width, depth, surface and model.
- **Junctions:** Drag a point onto another line of the same kind and it snaps in place there. For more, see [Junctions and merging lines](#junctions-and-merging-lines).
- **Rings, rectangles and other closed lines** get a frame with white squares. Its corners make the shape larger or smaller in proportion, its sides change only the width or the depth, and the cross in the middle moves it. The shape itself stays intact, also one drawn by hand. The width of the river or road stays the same, and hedges and walls get more pieces instead of longer ones. **Ctrl** snaps in steps of 0.5 m.
- **Hard edge** switches a road between a sharp and a blended edge, see [Roads with a hard edge](#roads-with-a-hard-edge).
- **Irregular** sets how much the edge and width of roads vary. **Different edge** rolls a new one.
- **Fit to terrain** draws a river or road along the same path again, for example after you stamped a mountain there. This is also how rivers from older versions get the new waterfalls.

**Walls, fences, hedges, jetties and bridges** offer two more things:

- **Swapping:** All models of the same category are listed on the left. One click turns a stone wall into a city wall, for example.
- **Point is a corner:** The row bends sharply there instead of curving on. If you connect two walls at an angle, the corner is created by itself.

Rows from older maps can be edited like this too; the add-on recognizes them by their pieces. If the eraser has split a wall, each remainder becomes its own line. Rows have no Y axis: they follow the ground, and bridges follow their two ends. If you drag an end close to another row of the same model, it snaps in place there.

The height of a point is measured from the ground below it; in between, the line runs smoothly from one point to the next. Each point moves on its own, the others stay where they are. This gives roads an embankment or a cutting, and rivers lie higher or lower. A river never flows uphill, though: from a raised point the water runs down both sides, and into a lowered one from both sides. If a point lies in a lake or another river, that water determines the height. Roads that do not flatten the ground have no Y axis.

Where the line used to be, the old ground comes back. Whatever you have done there with other brushes since then is kept. Other lines that cross it are redrawn to match. Spots rounded with *Smooth shore* disappear together with the old course; go over the new one again if needed. The add-on only knows rivers and roads from very old maps as finished ground, so they can no longer be edited.

## Placing trees

**Trees** shows the next tree transparently at the mouse. Releasing places exactly that one. While you hold the mouse button you can still move it, and **Esc** cancels.

- You set **Size** and **Rotation** on the left, or faster with **Ctrl + mouse wheel** and **Ctrl + Shift + mouse wheel**.
- **Vary each one** rotates each tree randomly, changes its size slightly and switches between the models. Without the check mark, all are placed exactly as set, and you choose the model yourself.
- **Shift** circles the nearest tree in red; a click removes it.
- To paint an entire forest, keep using **Scatter**.

## Grass

**Grass** paints drawn *Blades* or finished models: Tussock grass, Meadow grass, Wheat, Reeds, Pampas grass and Dry grass. **+ Custom grass model …** adds your own. For models you set **Density** in tufts per square meter, **Height** and **Width**; every spot remembers its model and values. They sway in the wind too, bend away from the character and count as tall grass from a height of 0.5 m. Painting over them swaps the model. Up to 255 different ones fit on one map.

The *Blades* have four sliders: **Density** says how many blades each tuft has, from 1 to 60. Then there are **Height** in meters, **Width** of the blades in centimeters and **Tufts** per square meter. **Lawn**, **Meadow** and **Tall** set them to match. Every spot on the map remembers its values, so short lawn and tall grass fit side by side. Paint over existing grass to change it.

In the game, grass counts as tall grass from 0.5 m. Only then does `terrain.is_tall_grass(pos)` return true, and only then are the signals `tall_grass_entered`, `tall_grass_exited` and `tall_grass_step` emitted. `terrain.grass_height_at(pos)` gives the exact height; 0 means no grass. Grass from older maps stays as it was, 0.75 m high.

## Your own models

Included are a jetty, two bridges, a fence, three walls, a hedge, trees, bushes, flowers, stones and plants for slopes. Each tool shows its types with a preview image. After you click one, its models appear below:

- **Clicking a model** replaces it. Hedges and trees already placed change too.
- **+ Add model …** mixes in more variants.
- **Restore original** brings the included model back.
- **More settings …** opens name, category, randomness and collision in the inspector.

You create **your own jetties, bridges, walls, trees, bushes, plants and objects** in the matching tool, for example with **+ Custom bridge …**. First you choose the models, then a **preview image**. Every type needs one, in any format. If there is an image `my_bridge.png` next to `my_bridge.glb`, it is used automatically. The add-on also applies the settings that a bridge or wall needs.

Your own types from older versions are kept: chains are listed under the walls, floating ones under the jetties, everything else under *Objects*. You move them with *Category* in the inspector, and give them their image under **Preview**.

## Buildings

You place buildings as normal scenes in Godot, so they keep their doors, scripts and lights. Then select the building and click **Fit ground** above the 3D view:

- The ground becomes level under the building's footprint and runs out softly all around. The building stays where it is.
- Grass, flowers, trees and bushes on the site disappear. Hedges, fences and walls remain.
- The height is taken from the building's origin if that is close to its bottom edge, otherwise from the bottom edge. A foundation may therefore reach into the ground.
- Several selected buildings can be done at once. **Ctrl + Z** undoes everything.

## Junctions and merging lines

If a line starts or ends on another one of the same kind, the two are joined there. A green circle shows beforehand where it will snap in place. This works at the ends of the other line and anywhere in between, both while dragging and with **Edit line**, and any number of lines can leave from one point.

- **Moving:** If you drag the junction, all lines attached to it move along. Their other points stay. One Ctrl + Z undoes everything.
- **Detaching:** Click the point and then **Detach from junction**; after that, this line can be dragged away on its own.
- **Roads** get rounded corners. The one built first keeps its surface and height, the other one runs up to it.
- **Walls, fences, hedges, jetties and bridges** meet exactly at the point. Rows of the same kind can be joined, for example a fence and a brick wall.
- **Rivers** merge or split. They only attach with their ends, and the river you drag them onto determines the water level.

Junctions work within one map, not across its edge.

## Connecting roads and walls to objects

The **TerrainConnector** node is a connector for lines, for example in front of a front door or at a town gate:

1. Give the house a **TerrainConnector** as a child, ideally right in its own scene. Then every house of this kind brings its connectors along.
2. Move it to where the line should attach. The yellow arrow (-Z) shows which way the line leaves.
3. Under **Connects**, check what may dock: Road, Wall and fence, Hedge, Jetty, Bridge or Other rows. **Reach** says how close the end of a line has to come.

If a matching line starts or ends nearby, the arrow turns green and the line snaps in place exactly there. This applies while dragging and with **Edit line**. Freely drawn lines start off in the direction of the arrow; those drawn with Ctrl stay straight. Roads that flatten the ground arrive at the height of the connector, up to 4 m above or below the ground.

If you move or rotate the house, the lines follow once you release it, and their other end stays where it is. One Ctrl + Z undoes both. Renaming does no harm. To detach a line, drag its point away with **Edit line**. If you delete the house, the lines stay.

This only happens in the editor. In the game, roads and walls are fixed parts of the map. On the tablet your objects are only boxes, so nothing snaps to them there. Existing connections are kept as long as you do not move the end.

## Adding your own assets automatically

Put models and images into `res://assets/terrain_editor`, then click **Add … new files** at the top of the toolbar. The add-on writes an entry for each asset into `terrain_assets.cfg` and creates walls, trees, grounds, foliage or decals from it. In the cfg you change kind, name and settings. If you replace a model, the new one also appears on finished maps. With `[included]` you can [hide](addons/terrain_editor/MODELS.md#hiding-included-assets) all or some of the included assets there. All kinds and values are listed in [MODELS.md](addons/terrain_editor/MODELS.md#many-assets-at-once-terrain_assetscfg).

## Your own roads, paths and grounds

Click a ground in **Road** or **Paint** and replace it under **Texture**. **+ Custom type …** creates a new surface from a texture, for example boardwalk or crushed stone, with name, tile size, edge and curb. 16 custom types are possible, roads and grounds together. A map only loads what is painted on it. More than four custom ones on the same map noticeably cost graphics performance.

**Relief:** All grounds have a normal map and, up close, a parallax effect that gives stones and joints depth. The **Relief** slider sets the strength for each ground; 0 is smooth.

- If you choose `stone_color.jpg`, the add-on automatically adds `stone_normal.jpg` and `stone_height.jpg` from the same folder.
- If they are missing, it calculates the relief from the brightness of the texture: bright is up, dark is down. If that doesn't fit, you can choose **Normal** and **Height** individually.
- In the terrain's inspector, *Relief* and *Parallax* can be switched off under **Performance**, and *Parallax Range* determines how far the effect reaches.

Everything of your own is stored in `res://terrain_objects/` and is kept when the add-on is updated. The look applies to all maps that use `terrain_objects/appearance.tres`. New maps do so automatically; for older ones you assign it in the inspector under **Appearance**.

What models and textures must meet is described in the **[spec sheet](addons/terrain_editor/MODELS.md)**.

## Foliage: flower meadows and dense growth

Click one or more types and paint; the selected ones are mixed. **Density** sets the brush, **Per m²** the type. The slider goes up to 100 plants per square meter, and you can type in more. Roads, sand, cliffs and water are left clear automatically. If you later paint a road through the meadow, the growth gives way, and it comes back when the road is gone.

- **+ Image …** turns an image with a transparent background into a plant, **+ Model …** takes small 3D models. Several at once are mixed.
- Below that you replace, add or remove a type's images and models. What is already painted changes too.
- **More settings …** opens size, color, wind, view distance, shadow and location. With *Wo: Unter Wasser* (where: under water) a type only grows on the bed.

**Very dense growth** costs graphics performance. For each plant, the view distance counts squared: half as far needs only a quarter of the plants. For phones, dense and near is better than dense and far. The toolbar warns you from 100,000 plants within view distance.

Your own types are stored in `res://terrain_objects/foliage/`. Foliage does not block anything and does not count as tall grass. For things with collision there is **Scatter**.

## Details: decals and tint

**Decals** stick to any surface. You see a preview under the mouse of what will be placed. A click places one, dragging leaves a trail. With **Scattering** they spread randomly around the mouse.

- **+ Custom images …** creates a new type from images with a transparent background. In every type, images can be replaced, added and removed; decals already placed change too.
- **More settings …** opens color, rotation, wet gloss and view distance. *Follows Stroke* turns the images in the drag direction, as with the footprints.
- Decals only stick to your own models in the scene, such as houses, if these have a collision. There, a decal can also show up on characters walking past; on terrain, walls and trees it does not.
- Decals on the ground move along when you change the terrain. On walls and trees they stay where they are.

**Tint** only colors the ground; its pattern stays visible. Six tones are ready to use, and any other color works too. Under **Shape** you can use your own image as the brush shape: bright spots add color, dark ones do not. One color value is stored every 50 cm; for fine drawings, use decals. Tint does not color grass and flowers.

**Only certain steepness** in *Paint* and *Tint* only paints where the ground is as steep as you set, for example snow on flat spots or dirt on slopes. Whatever is affected lights up inside the brush circle.

Your own decals are stored in `res://terrain_objects/decals/`.

## Water depth

| Water | Depth |
| --- | --- |
| River | 1 to 5 m |
| Lake | 1 to 15 m |
| Sea | 1 to 30 m |

- **Fixed value:** equally deep everywhere.
- **Variable (from – to):** alternates widely between shallow and deep spots.
- **Natural variation:** uneven bed that deviates by ±10 to 50% from the value you set. The limits in the table still apply.

Water always gets shallower toward the shore. To reach the full depth, it has to be wide enough; the toolbar tells you the required width. Without **Shore stays walkable** the shore becomes steeper and even narrow water very deep, but then you can no longer get out on foot. Paint over existing water with a different depth to change it.

In the game: `terrain.water_kind_at(pos)` returns `River`, `Lake`, `Sea` or `Pond`, `terrain.water_depth_at(pos)` the depth in meters.

## Water and bridges

**Pond:** Choose it under *Kind* in the **Lake** tool, in Godot, in the app and in the browser. Its walls are steep and automatically get the texture of your slopes; with **Slope texture** you give them a different one. Three presets set everything at once: *Blue* with blue water almost up to the meadow, *Forest* with clear water over forest floor and *Mud* with an almost black bed. *Bed*, *Clear water*, *Rock rim* and depth can also be changed individually. If you start inside a pond, its water level and rock rim still apply. You cannot get out over the walls on foot, but that only matters with `terrain.water_blocks = false`.

A river follows the terrain from top to bottom. It flows down gentle slopes and turns into rapids as they get steeper. From about 27° and a height of 0.7 m it plunges down as a waterfall. On long mountain slopes it cuts into the ground and falls in several steps with pools in between: the steeper, the fewer and higher. There the bank is made of rock instead of sand. The water visibly speeds up before the edge, falls in strands and runs out as foam in the pool. How thick it falls depends on the depth and current of the river; *Waterfall Thickness* in the inspector makes it thinner or more massive. Stones, characters and floating things in the waterfall automatically get a rim of foam. At its edge, sides and foot there are automatically **rocks** that hide gaps to the cliff. Each waterfall rolls its own, and they are in the same place again after loading. In the inspector under **Waterfall** you can switch them off, enlarge them or roll new ones with *Rocks Randomness*. Under *Custom Rocks* you can enter your own models. The color steps and foam edges are inspired by the [Waterfall shader](https://godotshaders.com/shader/waterfall-shader/) by BluePhoenix1 (CC0). At the foot of wide rivers the fall washes out a deeper bed, along with spray and, in the game, a rushing sound. Volume, your own sound and mist are in the inspector under **Waterfall**. Filling in (Lake with Shift) also removes the waterfall.

The character is stopped at the shore, but can always get out of the water. For surfing in the game, set `terrain.water_blocks = false`. For a crossing, choose **Bridges** and drag from bank to bank. The bridge runs straight from one end to the other, and *Arch* raises the middle. If you raise a bank later, it moves along. A **jetty**, on the other hand, follows the water and the ground. Your own bridges as normal scenes work too: the barrier opens under anything that has collision. If a bridge is only added while the game is running, call `terrain.refresh_blockers()` afterwards.

## Current, buoyancy and waves

- **Current:** A river remembers which way it flows when you drag it. The **Current** slider sets the speed; on slopes and before waterfalls it flows faster by itself, and in lakes the current fades out. On level ground, the direction you drag in counts. Connected rivers adjust to each other as you drag: the water runs from waterfalls and river sources to the next waterfall, lake or river end, even if you drag an arm backwards. Drag along rivers from older maps once more and they will have a current too.
- **Character:** If it stands in water more than knee-deep, the river carries it along. This works with any `CharacterBody3D` and can be switched off in the inspector under **Water** with *Current Pushes*. It only gets into deep water with `terrain.water_blocks = false`. `example/player.gd` shows how a character swims.
- **Floating things:** Give a `RigidBody3D` a **TerrainFloater** as a child. It then floats, drifts along and plunges down waterfalls. *Immersion* determines how deep it lies in the water. Example: `example/flotsam.gd`.
- **Sea:** Waves rise, run toward the beach, break just before it and draw back again. The sand stays wet and dries until the next one comes. Floating things move along. In the inspector under **Sea** you find **Wave Height**, **Wave Spacing** and **Tempo**. Maps next to each other need the same values.
- **Rings:** The character, monsters and floating things leave rings and a wake. Your own waves, for example for a fishing hook: `terrain.make_wave(pos, 0.8)`.

```gdscript
# Let the current carry your own monsters or boats along
func _physics_process(delta: float) -> void:
	move_and_collide(terrain.current_at(global_position) * delta)
	terrain.make_trace(self) # Waves, not needed for monsters from spawn zones.
```

The flatter the beach, the further the water runs up, 6 m at most. On steep coasts it only rises and falls against the wall, and toward river mouths the waves fade out. Lakes and rivers stay calm. `water_height_at(pos)` moves with the waves, while `water_height_at(pos, false)` and `water_depth_at(pos)` stay with the calm water level. Likewise, `is_water()`, the barrier at the shore and the signals only count the painted sea, not the wave on the beach. The wet sand is only drawn by the full ground shader with Forward+ or Mobile, not by the fast one for phones and not by the tablet editor.

The water itself stays where you painted it. It does not back up and does not run out. At most 64 rings are visible at the same time; older ones disappear first.

## Areas: towns, routes, music and events

1. Choose **Area** and click **+ Town**, **+ Route** or **+ Event**.
2. Paint the area onto the map. It is invisible in the game.
3. Set name, color, music and event on the left.

Areas may overlap, so an event can lie in the middle of a town. Erasing and **Shift** only remove the selected area. 31 fit on one map, and you can use the same area on several maps. The files are in `res://terrain_objects/areas/`.

**Music** changes by itself with a soft fade as soon as the character enters an area. If several overlap, the highest *Rank* counts; if they are equal, the one entered last. If none has music, the *Base Music* from the inspector plays (group **Areas**). If the next scene has the same music, it keeps playing through the scene change. For battles, `terrain.area_music = false` fades it out.

**In the game** the terrain reports what happens. The player is the same node as for the spawn zones:

```gdscript
func _ready() -> void:
	terrain.area_entered.connect(_on_entered)
	terrain.area_event.connect(_on_event)

func _on_entered(area: TerrainArea) -> void:
	if area.kind == TerrainArea.Kind.TOWN:
		$PlaceName.text = area.name

func _on_event(event: StringName, _area: TerrainArea) -> void:
	if event == &"guard_speaks":
		$Dialog.start("guard")
```

- **Several maps in one scene:** Connect the signals of every map. A route that crosses the border is still reported only once.
- **Only the first time:** What has already been triggered is stored in `TerrainWorld.finished_events`. Save this list with your save game, set it again when loading and clear it for a new game.
- **Further details** such as weather or level go under *Properties* in the inspector, and you read them with `area.properties`.
- Only the position on the map counts, not the height. So on a bridge above the area, you are inside it too.

## Spawn zones: visible monsters in the open world

1. Choose **Spawn zone**, click **+ New zone …** and select the scenes of your monsters.
2. Paint the zone onto the map. It is invisible in the game.
3. Use **Erase** or hold Shift to take away what is too much.
4. Set the frequency for each monster and use the icon next to it to switch between land and water.

The trash can next to the name deletes a zone together with everything painted with it in the open scene. **Ctrl + Z** brings it back. If another map still uses it, it stays in the list, and a message names the file.

In the game, the monsters appear around the character, outside the field of view or at some distance. If the character walks far away, they disappear again. Those that were defeated or removed by the game are replaced after a while.

With **Filled from the start**, the full number is already spread over the entire zone when the game starts, even right in front of the character. These monsters stay, no matter how far away the character is. The count then applies to the whole zone.

**Count** and **Respawn** are in the toolbar; distances, groups and required space are under **More settings …**.

The zone only places the scenes; the monsters bring their own behavior. Their position is already set before `_ready()`, so they can use it as the center of their territory. The player is the node assigned in the inspector, otherwise the first one in the group `player`.

```gdscript
func _ready() -> void:
	terrain.monster_appeared.connect(_on_new_monster)

func _on_new_monster(monster: Node3D, zone: TerrainSpawnZone) -> void:
	print(monster.name, " in ", zone.name)

func _after_battle(monster: Node3D) -> void:
	monster.queue_free() # The zone takes care of a replacement later.
```

For battles or cutscenes: `terrain.spawn_monsters = false` pauses everything, `terrain.remove_monster()` clears it all away.

## Drawing on the tablet

The map can be edited in the browser of a tablet, for example with the pencil on an iPad. The pencil paints, fingers rotate and move the view.

1. Save the scene, select **TerrainWorld** and click **Edit on tablet** above the 3D view. The first time, the add-on downloads the page for this from GitHub, about 13 MB.
2. Scan the QR code with the tablet's camera. Tablet and computer must be on the same Wi-Fi. If Windows asks about network access, allow it for private networks.
3. Draw, then tap **Send to Godot** at the top. The changes appear in the scene right away, and **Ctrl + Z** undoes them. As always, they are saved with the scene.

- **Several maps:** If maps lie next to each other in the scene, the selected one and up to three neighbors come along. Strokes continue across the border. Under **Maps** you jump to a map or hide it with the eye. Hidden maps stay unchanged. Rotated or scaled maps are left out, as is one that uses the same file as another.
- **Matching borders:** Also under **Maps**. **Match now** closes all visible borders, meeting in the middle between both maps. **Match automatically** does this when you switch it on and then after every stroke at the edge; in that case the map next to it follows the painted one.
- **Your own textures** for grounds, roads, slopes, decals, foliage and brush shapes come along. Your own models appear in the browser as a box of their size, or as they really look with *Load all models*. Nothing about them changes in Godot.
- **Objects from the scene:** Whatever you have placed next to or on the maps yourself in Godot, such as characters and houses, appears as a gray box or, if you like, as the real model. In the browser you switch this on under **Map → Get again from Godot**, in the app already on the start screen. Under **Edit → Move** you select an object or jump to it from the list. Drag the object itself to slide it over the ground, or use the colored axes to move it precisely, up and down as well. With **Rotate**, three rings appear for turning it. *Snap* works in steps of 50 cm and 15°. After sending, it is in the same place in Godot too, and **Ctrl + Z** undoes it there. If the names above the objects bother you, switch off **Show names**. The device remembers your choice. Lights, cameras and invisible things are left out.
- **Areas and spawn zones** are not shown on the tablet and stay unchanged in Godot.
- If the map has changed in Godot since the tablet loaded it, Godot asks before it replaces anything. *Map → Get again from Godot* brings the latest version to the tablet.
- The browser remembers changes that have not been sent. After reloading, you continue with them.
- The server only runs until you stop it in the same dialog or close Godot. Only someone who knows the code can get the map. The connection is not encrypted, so only use it in networks you trust.
- None of this ends up in the finished game.

### App for iPad and iPhone

The same controls are available as a native app. It draws with Metal instead of in the browser and shows **your own models as they are**, not as boxes. Models and textures stay stored on the device, so the next time it only loads what has changed. With *Open last map without connection* you can continue on the go and send later.

1. Download `TerrainEditor.ipa` from the [latest release](https://github.com/Stein-N/Goddot-Terrain-Editor/releases/latest). It appears there a few minutes after the add-on.
2. Install the file with a tool such as Sideloadly or AltStore and your Apple ID. With a free Apple ID it is valid for seven days and must then be renewed, with a developer account for a year. Developer mode must be on for this on the device.
3. In Godot, click **Edit on tablet** as above and choose **Scan QR code** in the app. The first time, iOS asks for the camera and the local network; the app needs both.

App and add-on must match. If the app reports different versions, install the latest one.

- **Load all models** on the start screen also fetches the models of everything in your scene. This takes longer the first time and needs more memory. Characters stand in the pose they currently have in Godot.
- **When connecting**, it shows how many assets are already loaded and then prepares all textures, models and shaders. This takes longest the first time, but nothing stutters later while you paint.
- **Custom shaders** on models come along, including your own `.gdshaderinc` files. Scripts, animations and collisions stay in Godot.
- **Developing on a PC:** `godot --path . res://app/app.tscn` starts the app; the controls are then available at `http://127.0.0.1:8075`. After adding new icons, run `tools/build_app.gd`. The native module is in `app/ios/modul` and can only be built on a Mac; `.github/workflows/app.yml` takes care of that.

## Connecting maps

- **In one scene (open world):** Choose **Connect maps**, click a compass direction and then **+ New map here**. The new map lies right next to it, and heights, paths and rivers continue across the border.
- **Separate scenes (town and surroundings):** Click **Match to another scene …** and choose the neighbor's `_map.res`.

This only changes the edge of the currently selected map. For all connected maps in a scene there are also:

- **Match all borders** matches them to each other, meeting in the middle, and only where they differ.
- **Match automatically** makes the map next to it follow after every stroke at the edge. **Ctrl + Z** undoes both together.

Trees, hedges, areas and zones do not carry over across the border. All maps in a scene are loaded at the same time.

## LOD: less detail in the distance

Trees, bushes, hedges, fences, walls, jetties, flowers, stones and the rocks at waterfalls become simpler step by step with distance, in curved rows too. The levels blend softly into each other instead of popping.

- **Model Details** in the inspector under **Performance** shifts this for all models. 0.5 already simplifies at half the distance, 2 only at twice the distance.
- **Soft Transition** next to it sets the distance over which a change takes place. 0.3 means: over the last 30% of the distance. 0 switches abruptly and saves a little performance.
- Soft transitions work for models with `StandardMaterial3D`, which is also what `.glb` files bring. With custom shaders, glass or special effects such as rim, Godot switches abruptly.
- Your own models without LOD levels automatically get some when loading. The add-on leaves out levels that no longer resemble the model.

The ground has a coarser level from 70 m; from 42 m it morphs into it continuously. Tall grass and foliage shrink away softly before their view distance ends, and decals fade out.

## Drawing only visible grid cells

The terrain consists of grid cells of 32 × 32 m. With **Grid** at the very bottom of the toolbar you set 8, 16 or 32 m; in the inspector it is called *Grid Size*. Smaller cells can be hidden more precisely but need more draw calls. The painted map does not change.

With **Only Visible** in the inspector under **Performance**, the game hides every cell that the game camera does not see, including grass, trees, water, decals and waterfalls. Collision, sound and monsters keep running there.

- **Visibility Edge** keeps some of the surroundings of the field of view, so that shadows of trees and hills next to it do not disappear.
- **Visibility Camera** sets which camera decides. If empty, it is the currently active one.
- Cells behind a hill count as visible here if they are in the field of view. *Hills Occlude* takes care of that, see below.
- With split screen or a minimap, better leave it off, otherwise cells are missing there.

If there is only one camera in the game, this hardly gains any speed: Godot does not draw cells outside the picture anyway. It is worth it if another camera shows the same terrain and should only show the part around the character.

It is on in the example scenes. **K** switches to the overview camera (`example/overview.gd`), which shows from above what is currently being drawn, and **N** toggles the hiding. In code: `terrain.only_visible = true`; `terrain.visible_grids()` returns the number of cells shown and of all cells.

## Games for phones

On Android and iOS and when [drawing on the tablet](#drawing-on-the-tablet), the ground is automatically drawn with a faster shader. It blends at most two grounds per pixel, leaves out parallax and only shows the relief on paving, gravel, rock and similar grounds up close. With **Shader** at the very bottom of the toolbar you set it for all maps in the scene: *Automatic*, *Full* or *Fast (mobile)*. This applies in the editor and in the game, so you see while painting how it will look on a phone. For a single map, the same setting is in the inspector under **Performance** as *Ground Shader*, in code: `terrain.ground_shader = 2`. In the example scenes, **H** switches it. *Full* also applies on phones and is far too slow there, so choose *Automatic* or *Fast* for exporting.

In the game, the fast version saves in further places without you noticing:

- Decals on the ground become thin surfaces that follow the terrain. Real decals slow phones down a lot, and more than eight per grid cell are not shown at all. Decals on walls and models remain real decals, so use those sparingly.
- The ground calculates the light of the sky only once. If the sky changes, for example over the course of a day, it goes back to calculating it exactly for that time. You can switch this off under **Performance** with *Sky Light Fixed*.
- The coarser ground mesh already starts at 35 m instead of 70 m.

Older phones without usable Vulkan, such as a Galaxy S8, are automatically drawn by Godot with OpenGL (*Compatibility*). A sun with shadows is much brighter there than usual. In the example scenes, `example/sun.gd` on the sun compensates for this and also uses more economical shadow settings on phones. For your game you can attach the script to your sun; with different lighting, adjust the values at the top of the script.

These project settings help the most, and the example project already uses them:

- `rendering/scaling_3d/scale.mobile` to 0.65: the 3D image is rendered smaller, while text and buttons stay sharp.
- `rendering/anti_aliasing/quality/msaa_3d.mobile` to 0: no anti-aliasing.
- `display/window/frame_pacing/android/enable_frame_pacing` off: otherwise Godot held the test device at 20 frames per second even when it could do more.
- `rendering/rendering_device/pipeline_cache/save_chunk_size_mb` to 0.001: otherwise Godot does not keep the compiled shaders on Android, and the game stutters at the same spots again after every start.

And these are the most common things that slow down your own scenes:

- Shadows of the sun: with two splits (*Directional Shadow Mode: PSSM 2 Splits*) and a range of 50 m they cost much less than with four splits and 90 m. Each split draws the surroundings once more.
- Godot's standard shapes: a `SphereMesh` has over 4000 triangles by default. For small characters, *Radial Segments* 24 and *Rings* 12 are enough, for eyes half of that.

## Leaving out what hills hide

With **Hills Occlude** in the inspector under **Performance**, the game does not draw what lies completely behind hills and cliffs: terrain, trees, water, but also characters and buildings (occlusion culling). The add-on switches on everything it needs by itself; you do not need the project setting.

- It is worth it on mountainous maps, most of all with small grid cells. On flat maps it brings nothing and only costs some CPU, which is why it is off by default.
- Leave it off for caves and cellars below the terrain, as the ground would hide them.
- Walls and houses do not hide anything by themselves. For large buildings, place an `OccluderInstance3D` with a box inside, slightly smaller than the house.
- If your game digs up the ground, the occluder is adjusted too.

## Colors

In the inspector under **Appearance** you can also change the colors of ground, grass and water. The included ground textures are recolored in the process. This is also where you find the angle from which slopes turn into rock.

## Maps and files

When you save the scene, the add-on stores the map next to it as `<scene>_map.res`. If the scene has never been saved, the map ends up in the project folder and is named after the topmost node. If you copy a scene, both use the same map at first. The terrain then shows a warning, and **Create own copy** separates them.

## Querying in the game

```gdscript
@onready var terrain: TerrainWorld = $TerrainWorld

func _ready() -> void:
	terrain.player = $Player # Or put the character into the group "player".

func _footstep_sound(pos: Vector3) -> void:
	print(terrain.ground_at(pos)) # e.g. "Paving"

func _is_hidden(pos: Vector3) -> bool:
	return terrain.is_tall_grass(pos) # For sneaking up
```

There are also: `height_at(pos)`, `rock_at(pos)`, `is_tall_grass(pos)`, `grass_height_at(pos)`, `is_water(pos)`, `water_height_at(pos)`, `sea_wave_at(pos)`, `water_depth_at(pos)`, `water_kind_at(pos)`, `current_at(pos)`, `make_wave(pos, strength)`, `make_trace(node)`, `area_at(pos)`, `areas_at(pos)`, `areas_here()`, `spawn_zone_at(pos)`, `monster()`, `is_on_map(pos)` as well as the signals `area_entered`, `area_exited`, `area_event`, `monster_appeared`, `monster_vanished`, `tall_grass_entered`, `tall_grass_exited`, `tall_grass_step`, `water_entered` and `water_exited`.

## Limitations

- No caves or overhangs; even a *Ledge* always reaches down to the ground. Use your own models for those.
- A map is at most 256 × 256 m in size. Larger worlds consist of several connected maps.
- Maps are not streamed in automatically when the player approaches.
- Decals are only shown by Forward+ and Mobile, not by the Compatibility renderer. By default, Forward+ displays at most 512 lights and decals at the same time. Mobile shows at most eight per mesh, so with many of them some are missing there.
- The Compatibility renderer shows all colors brighter than Forward+, and foliage looks darker than the ground there.

## For developers

```
godot --headless --fixed-fps 60 --path . --script res://tests/test_terrain.gd   # Checks
godot --headless --fixed-fps 60 --path . --script res://tests/test_water.gd    # Water and jetties
godot --headless --fixed-fps 60 --path . --script res://tests/test_exchange.gd # Custom models and textures
godot --headless --fixed-fps 60 --path . --script res://tests/test_current.gd # Current, buoyancy, waves
godot --headless --fixed-fps 60 --path . --script res://tests/test_world.gd      # Scattering, spawn zones, connecting maps, waterfall
godot --headless --path . --script res://tests/test_building_site.gd                  # Fitting the ground under buildings
godot --headless --path . --script res://tests/test_slope.gd                      # Slope brush
godot --headless --path . --script res://tests/test_shapes.gd                    # Brush shapes, stamps, steepness filter
godot --headless --path . --script res://tests/test_mountain_river.gd                 # Rivers and waterfalls on stamped mountains
godot --headless --path . --script res://tests/test_slope_textures.gd              # Finding, retexturing and painting slopes
godot --headless --path . --script res://tests/test_patches.gd                  # Area tool
godot --headless --fixed-fps 60 --path . --script res://tests/test_types.gd      # Categories, preview images, bridges
godot --headless --path . --script res://tests/test_connecting.gd                 # Connecting two lines
godot --headless --path . --script res://tests/test_rows.gd                    # Walls and bridges as lines, trees, grass
godot --headless --path . --script res://tests/test_connector.gd                 # Lines attached to objects, irregular roads
godot --headless --path . --script res://tests/test_import.gd                   # Custom assets via terrain_assets.cfg
godot --headless --path . --script res://tests/test_grass_models.gd              # Finished models for the grass brush
godot --headless --path . --script res://tests/test_migration.gd                # Converting projects with German file names
godot --headless --path . --script res://tests/test_junctions.gd                # Junctions of roads, walls and rivers
godot --headless --path . --script res://tests/test_many_textures.gd            # Replaced slope textures, custom roads and grounds from the ninth on
godot --headless --path . --script res://tests/test_slope_plants.gd              # Trees and plants on slopes
godot --headless --fixed-fps 60 --path . --script res://tests/test_areas.gd    # Towns, routes, events, music
godot --headless --path . --script res://tests/test_lines.gd                    # Editing lines afterwards
godot --headless --path . --script res://tests/test_outlines.gd                 # Rings and rectangles that stay empty inside
godot --headless --path . --script res://tests/test_hard_edges.gd               # Roads with a hard edge, protection from brushes
godot --headless --path . --script res://tests/test_shore.gd                      # Smoothing shores
godot --headless --path . --script res://tests/test_pond.gd                     # Ponds
godot --headless --fixed-fps 60 --path . --script res://tests/test_nature.gd     # Water depths, sea, foliage
godot --headless --fixed-fps 60 --path . --script res://tests/test_sea.gd      # Sea waves, beach, floating things
godot --headless --fixed-fps 60 --path . --script res://tests/test_details.gd   # Decals, tint, normal maps and parallax
godot --headless --path . --script res://tests/test_updater.gd                # Update button with a local test server
godot --headless --fixed-fps 60 --path . --script res://tests/test_tablet.gd    # Exchange with the tablet: package, QR code, server
godot --headless --path . --script res://tools/build_web.gd        # create release/godot_terrain_editor_web.zip, the page for the tablet
godot --headless --path . --script res://tools/build_release.gd    # create release/godot_terrain_editor.zip
godot --headless --path . --script res://tools/build_models.gd    # recreate the included models, with "-- hang" only those for slopes, with "-- bridges" only the bridges
godot --path . --script res://tools/build_previews.gd              # draw the preview images of the types, without --headless
godot --headless --path . --script res://tools/build_grounds.gd     # redraw ground textures and relief maps
godot --headless --path . --script res://tools/build_slopes.gd     # rock face and other slope textures, run after build_grounds.gd
godot --headless --path . --script res://tools/build_decals.gd  # redraw the included decals
godot --headless --path . --script res://tools/build_brushes.gd -- <brushes folder from Terrain3D>  # convert the brush shapes again
godot --headless --path . --script res://tools/build_showcase.gd      # recreate the showcase scene (overwrites it)
godot --headless --path . --script res://tools/build_example.gd   # recreate the example map (overwrites both)
```

To publish a new version: increase `version` in `addons/terrain_editor/plugin.cfg`, run `build_release.gd`, commit, and create a release on GitHub with the matching tag (e.g. `v1.0.0`). The files `release/godot_terrain_editor.zip` and `release/godot_terrain_editor_web.zip` must be attached under exactly these names.

The page for the tablet is in `web/`. Exporting it requires `web_nothreads_release.zip` from Godot's export templates in `release/web_vorlage/`. If the structure of the packages in `terrain_package.gd` changes, `PROTOCOL` there must be increased.

## License

[MIT](LICENSE), Copyright (c) 2026 Stein-N. This also applies to the included models, icons and examples.

The brush shapes come from [Terrain3D](https://github.com/TokisanGames/Terrain3D), also MIT. The license text is in `addons/terrain_editor/brushes/LICENSE` and must stay with them.

This is an independent project and not an official offering of the Godot Foundation.
