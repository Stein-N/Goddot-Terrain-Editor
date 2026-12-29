# Spec sheet: models, textures and music for the Goddot Terrain Editor

What a model or texture must meet to work with the brushes. **Required** means: otherwise it will not work properly. **Recommended** means: it looks better or runs faster. When you add something, the add-on checks the most important points and reports anything unusual at the bottom right of the editor.

## In short

| | Hedge, fence, wall (chain) | Tree, bush, lantern (single) | Jetty, bridge | Tuft of grass | Road, path, ground (texture) |
| --- | --- | --- | --- | --- | --- |
| **File** | `.glb`, `.gltf`, `.tscn`, `.scn` | same as left | same as left | same as left | `.png`, `.jpg`, `.webp`, `.tga` |
| **Size** | 1 to 3 m long, ideally 2 m | real size in meters | 1 m long, at least 1.5 m wide | real size, 0.05 to 3 m high | 1024 × 1024 pixels |
| **Origin** | bottom center | bottom center of the trunk | center, at the height of the walking surface | bottom center | – |
| **Orientation** | longer side on X or Z | any | walking direction on X or Z | any | without direction |
| **Triangles** | up to 5,000 per piece | up to 10,000 | up to 1,000 | up to 200 | – |
| **Collision** | optional, otherwise automatic | optional, otherwise automatic | **Required** | none | – |
| **Preview image** | **Required** | **Required** | **Required** | recommended | – |

## Adding your own types

A type consists of one or more models and a preview image. This is how it gets into the toolbar:

1. Put model and image into a folder of your project, for example `my_bridge.glb` and `my_bridge.png`.
2. Choose the matching tool and click **+ Custom bridge …**, **+ Custom jetty …**, **+ Custom wall …** and so on.
3. Choose the model. If the image has the same name, the type is ready. Otherwise a second dialog asks for it; without an image nothing is created.

It is saved as `res://terrain_objects/<model name>.tres`. An update of the add-on leaves this folder alone. The add-on sets up what a type needs for each tool when it is created:

| Tool | *Category* | Default | Model |
| --- | --- | --- | --- |
| Jetties | *Steg* | Chain, *Floats* | 1 m long, with its own collision |
| Bridges | *Bridge* | Chain, *Schwimmt*, *Spans* | 1 m long, with its own collision |
| Walls | *Mauer* | Chain, *Vertical* | 1 to 2 m long, reaches slightly into the ground |
| Trees | *Baum* | Single, collision at the trunk | origin in the center of the trunk |
| Bushes | *Busch* | Single, long models become a hedge | looks good from all sides |
| Flowers | *Pflanze* | Single, without collision, 60 m view distance | up to 300 triangles |
| Objects | *Sonstiges* | Single, long models become a chain | anything |

Grass, foliage and decals have their own types and their own buttons in their tools, see below.

You can also do it by hand: create a new **TerrainObjectType** resource in `res://terrain_objects/` in the file system and fill in *Category*, *Scenes* and the *Default* column yourself. Several models in *Szenen* are mixed.

## Many assets at once: terrain_assets.cfg

The add-on turns files in `res://assets/terrain_editor` into types by itself. Which file becomes what is defined there in `terrain_assets.cfg`:

1. Put models and images into the folder, in subfolders such as `castle/` or `trees/` if you like.
2. **Add 3 new files** appears at the top of the toolbar. One click writes matching entries into the cfg, and the types are available right away.
3. The add-on guesses the kind from folder and file name. If it is wrong, change it in the cfg. This takes effect by itself after saving.

**Custom assets …** at the very bottom of the toolbar opens the cfg and creates it the first time with short instructions.

```ini
[wall/castle_wall]
name = "Castle wall"
models = ["castle/wall_a.glb", "castle/wall_b.glb"]
preview = "castle/wall.png"

[tree/oak]
models = ["trees/oak_*.glb"]
size = [0.9, 1.3]

[ground/forest_path]
texture = "ground/forest_path.png"
tile = 2.0

[ignore]
files = ["sources/*"]
```

- **`[kind/id]`:** The maps only remember the id. You may rename and move files as long as the cfg contains the new path. A changed id is a new type. Lowercase letters, digits, `-` and `_` are allowed.
- **Paths** start at the folder of the cfg, `res://…` works too. `*` stands for any characters in the file name; new matching files are added by themselves.
- **The cfg takes precedence.** What is defined there cannot be changed permanently in the toolbar. Everything else gets a default and stays the way you set it in the toolbar.
- **If there is an error**, the toolbar names the entry and line. The previous type stays, and the other entries still apply.
- **Deleted entry:** The type disappears from the selection, maps keep it. You can delete its file `res://terrain_objects/asset_<id>.tres` once no map needs it anymore. Grounds and slope textures stay until you remove them in the toolbar.
- **Older files:** The German words from earlier versions, such as `[mauer/…]` or `modelle`, are still understood.

| Kind | Files | Further values |
| --- | --- | --- |
| `jetty`, `bridge`, `wall`, `tree`, `bush`, `plant`, `object` | `models`, `preview` | `name`, `size` [from, to], `spacing`, `rotate`, `offset`, `row`, `long_axis` (automatic, x, z), `ends` (automatic, straight, round), `vertical`, `location` (ground, slope_upright, slope_clinging), `floats`, `spans`, `arch`, `view_distance`, `collision` |
| `grass` | `models`, `images`, `preview` | `name`, `density`, `height` (images only), `color`, `color_variation`, `wind`, `bends` |
| `foliage` | `models`, `images` | `name`, `density`, `height`, `size` [from, to], `color`, `color_variation`, `wind`, `bends`, `view_distance`, `shadow`, `grows` (land, under_water), `on_paths`, `on_sand` |
| `ground`, `slope` | `texture`, `normal_map`, `height_map` | `name`, `tile`, `relief`, `color`, `frayed`, `curb` |
| `decal` | `images`, `normal_maps` | `name`, `size`, `varies`, `opacity`, `color`, `rotate`, `follows_stroke`, `spacing`, `wet`, `view_distance` |

Texts and colors (`"#8fae5a"`) go in quotation marks, switches are `true` or `false`. Grounds and slope textures go into the shared look `res://terrain_objects/appearance.tres`. Maps with a different look do not see them. The add-on also finds preview images next to the model, and normal and height maps next to the texture, without an entry.

### Hiding included assets

If you only work with your own assets, you can remove the included ones from the selection in the same cfg:

```ini
[included]
hide = true
```

Or only some of them:

```ini
[included]
hide = ["tree", "grass", "wall/fence", "plant/slope*"]
keep = ["tree/broadleaf_tree"]
```

- **`hide`:** `true` for everything, an entire kind, or single ones as `kind/name`. The name from the toolbar counts, in lower case and with underscores instead of spaces: *Short grass* becomes `foliage/short_grass`. `*` stands for any characters.
- **`keep`:** Exceptions to that, written the same way.
- **Maps keep everything** that is already on them. If you take the entry out, the selection is complete again.
- **Customized** included types disappear too. Whatever you created with **+ Custom …** or via the cfg stays.
- **Grounds and slope textures:** What is currently in use stays, and so does the default texture for slopes. If there are no custom grounds, the included ones stay in the selection. The *Dirt track* under the roads is `ground/dirt`.
- **Tablet:** The same applies there as soon as you open the map again. Types that already appear on the map can still be selected there.

| Kind | Included |
| --- | --- |
| `jetty` | `jetty` |
| `bridge` | `wooden_bridge`, `stone_bridge` |
| `wall` | `fence`, `stone_wall`, `brick_wall`, `city_wall` |
| `tree` | `broadleaf_tree`, `conifer`, `slope_pine`, `crooked_broadleaf_tree` |
| `bush` | `hedge`, `bush`, `slope_bush` |
| `plant` | `flowers`, `slope_fern`, `ivy`, `cushion_flowers` |
| `object` | `stones` |
| `grass` | `tussock_grass`, `meadow_grass`, `wheat`, `reeds`, `pampas_grass`, `dry_grass` |
| `foliage` | `short_grass`, `wildflowers`, `daisies`, `fern`, `seagrass` |
| `ground` | `meadow`, `dirt`, `sand`, `rock`, `forest_floor`, `paving`, `asphalt`, `gravel` |
| `slope` | `rock_face`, `layered_rock`, `slate`, `mossy_rock`, `limestone`, `earth_bank`, `ice_wall`, `rubble_stone` |
| `decal` | `moss`, `cracks`, `leaves`, `grime`, `puddle`, `footprints` |

Brush shapes and the drawn blades in Grass always stay.

## Preview image

- **Required:** Every type brings an image for the selection.
- **Format:** any that Godot can read, that is PNG, WebP, JPG, SVG, BMP, TGA, EXR, HDR, DDS or KTX.
- **Where:** choose it when creating the type, change it later under **Preview** in the toolbar. Without an entry, an image counts that has the same name as the type's `.tres` file or its first model and is in the same folder.
- **Recommended:** square, 128 × 128 pixels, transparent background, the model seen at an angle from the front and filling almost the whole image. Other sizes and aspect ratios are fitted, not distorted.
- **If it is missing,** the selection shows a question mark. The type can still be used.
- The image does not have to go into the finished game; it is only for the selection.

## For all models

**Required**
- **Scale:** 1 unit = 1 meter. In Blender, use *Ctrl+A → All Transforms* before exporting.
- **Up is +Y.** Blender's glTF export converts this by itself with *+Y Up*.
- **Origin at the ground:** The bottom edge is at height 0. Roots or a foundation may reach slightly below it, which helps on slopes.
- **Static meshes:** Visible `MeshInstance3D` nodes with their materials and all `CollisionShape3D` nodes are used.
- **Not used** are scripts, animations, skeletons, lights, particles and sounds. Place such objects on the map as a normal scene.

**Recommended**
- **Few materials:** 1 to 2 per model. Each additional one costs one more draw call per grid cell (8, 16 or 32 m).
- **Textures** of 512 to 1024 pixels. Leaves with *Alpha Scissor* instead of soft transparency.
- **LODs on:** Godot creates them by itself when importing `.glb`, as long as *Generate LODs* stays on. If they are missing, the add-on creates some when loading and discards levels where outline, surface or vertex colors change too much. Angular models made of many separate parts often get none this way, so your own levels are worth it for those.
- **`StandardMaterial3D` without special effects:** Only this lets the LOD levels blend softly into each other. Texture, color, vertex colors, metallic, roughness, normal map, emission, AO and alpha scissor are possible. With other materials the model pops between the levels.
- **Color variety through variants:** Several models in one type are mixed randomly.

## Chains: hedge, fence, wall

Pieces are placed along the drawn line without gaps. In curves the add-on bends each piece along; a single bend of 30° or more is mitered as a corner.

**Required**
- **Both ends fit together.** The left end of a piece directly meets the right end of the next.
- **Nothing sticks out beyond the ends.** The entire extent counts as the length, even a single leaf that sticks out.
- **Centered across the running direction** on the origin. In the running direction the add-on compensates by itself.
- **Longer side = running direction.** If a model is wider than it is long, set *Long Axis* to X or Z under *More settings …*.
- **Walls:** Switch on *Senkrecht* in the type so that they stay upright on slopes. Extend the model about 15 to 40 cm below the ground so that no gap remains at the bottom.

**Recommended**
- **Posts only at one end or in the middle.** If they are at both ends, they double up at every seam.
- **2 m long.** Shorter pieces (1 m) follow tight curves and hills better.
- **Build several variants with the same length.** The length of the first model determines the spacing.
- **Ends cut off straight** with the same cross-section. In curves they meet exactly.
- **At most 40,000 vertices and no bones.** Otherwise the piece is not bent and stays straight in curves.

Good to know: pieces are adjusted slightly in length so that the line comes out exactly. If you replace a model, the new one fills the existing places. Shorter pieces are repeated, much longer ones are compressed. If the new model is longer than about 3 m, it is better to draw the row again. There are no custom corner or end pieces.

**Free ends of hedges are round.** For this, the add-on wraps the model with its leaves and textures in a semicircle around the end; the row stays as long as you drew it. The half to the left of the running direction is used, so both sides should look similar. Under *More settings …*, *Ends* changes this for any type: *Straight* leaves the cut surface as it is, *Round Shape* also works for walls.

**At junctions** rows meet exactly at one point, where their pieces overlap. This looks clean if walls have the same thickness and height everywhere. A post or tower on top is a single object and is placed by hand.

## Houses and gates to connect to

Buildings are normal scenes and do not get onto the map through the editor. Roads and walls can still dock to them, using the **TerrainConnector** node as a child in the building's scene:

- **Position:** where the road or wall should attach, that is in front of the doorstep or centered at the end of the gate wall.
- **Direction:** The yellow arrow points toward −Z and away from the building.
- **Height:** that of the doorstep. Roads that flatten the ground arrive exactly there.
- **Gates:** two connectors for the wall, left and right, and two for the road, in front and behind. Under *Connects*, only check what fits in each case.

## Single objects: trees, bushes, lanterns

- **Origin in the center of the trunk**, not in the center of the crown. The object is rotated around it.
- **Good-looking from all sides**, because each piece is rotated randomly. For lanterns, switch off *Random Rotation*.
- **Size** varies between 90 and 115% by default and can be set for each type.
- **Extend roots 0.1 to 0.3 m deep** below the origin, then nothing floats on slopes.

Trees are placed one by one, at 20 to 300% of their size. So build models at normal size, and create separate variants when sizes differ a lot.

## Trees and plants for slopes

They grow out of a wall or cling to it. *Location* in the type determines which of the two applies; you find it in **Trees**, **Bushes** and **Flowers** under *More settings …*:

| | *Slope Upright* | *Slope Clinging* |
| --- | --- | --- |
| **For** | trees, bushes, ferns | ivy, vines, moss, cushion flowers |
| **+Y of the model** | always points straight up | points up along the wall |
| **+Z of the model** | points horizontally away from the slope | points out of the wall |
| **Origin** | where the trunk emerges from the rock | on the wall surface, for vines in the upper third |
| **Triangles** | up to 10,000 | up to 1,500 |

**Required**
- **Front on +Z.** In Blender this is −Y, that is the *Front* view (Numpad 1). If the model points backwards, the add-on reports it.
- **Trunk and roots reach into the slope:** 0.4 to 0.6 m toward −Z and slightly downward. Otherwise the base of the trunk floats on gentle slopes.
- **Centered sideways** on the origin. Toward the front it may extend as far as you like.

**Recommended**
- **First out, then up:** The trunk leads 0.5 to 1 m away from the slope before it turns upward. This keeps the crown out of the rock even on a vertical wall.
- **The back may be missing,** as nobody sees it. Leaves that stick out far need both sides.
- **Clinging plants at most 2 m wide** and 5 to 15 cm thick. On uneven rock, one part would otherwise be stuck in the ground while another sticks out.
- **Rotation** is only slight and to the side, up to about 28°. Two or three variants add more variety.
- **Collision:** For trunks that are solid or can be walked on, a capsule along the trunk. Clinging plants get none by themselves; for upright plants, switch off *Auto Collision*.

It is steep enough from about 37°. On flatter ground the scatter brush only places these types if *Only where it fits* is off.

## Foliage: images and models for dense growth

**From images**
- **Required:** PNG, WebP or TGA with a transparent background. The plant stands on the bottom edge of the image, without an empty margin below.
- **Hard edges:** Everything below 50% opacity is left out, so soft transitions look frayed.
- **256 to 512 pixels** in height are enough. The aspect ratio is kept, and you set the height in meters in the type.
- **Without shadows** in the image and seen from the side. It is turned into three crossed planes.

**From models**
- **Very economical:** 5 to 200 triangles, one material. A meadow quickly holds thousands of them.
- **Origin at the base**; the wind bends everything above it.
- **Material:** With wind above 0, the add-on takes over color, texture and vertex colors of a normal material. Custom shaders stay unchanged and get no wind.
- **Collision** is ignored.

## Grass models

For the **Grass** brush, created with **+ Custom grass model …** or via the cfg as `grass`.

- **One whole tuft per model,** not a single blade. 1 to 10 of them per square meter are usual.
- **Origin at the base,** in the center of the tuft. The wind bends everything above it.
- **At most 200 triangles,** one material. A meadow quickly holds thousands of them.
- **Size:** When you select it, the height of the model applies. The brush scales it to the height you set.
- **Material:** as with foliage. Color, texture and vertex colors of a normal material are taken over; custom shaders stay but get no wind.
- **Preview image** next to the model with the same name. If it is missing, the selection shows a question mark.
- Several models in one type are mixed. It is saved in `res://terrain_objects/grass`.

## Images for decals and brush shapes

**Decals**
- **Required:** PNG, WebP or TGA with a transparent background. Soft transitions are welcome here.
- **256 to 512 pixels** are enough. The aspect ratio is kept.
- **Leave a small margin,** otherwise the decal looks cut off.
- **Top edge:** On walls it points up, with *Follows Stroke* in the drag direction.
- **Several variants** of a motif are less noticeable as repetition.
- **Draw without shadows and gloss;** the light comes from the scene.
- **Normal maps** can be added in the inspector under *Normal Images*, in the same order.

**Decals on your own models:** Houses and other scenes need a `StaticBody3D` with a `CollisionShape3D`.

**Brush shape for Tint**
- Square, black and white is enough. Bright adds full color, black or transparent none.
- Only coarse shapes have an effect: a brush 10 m wide leaves about 20 × 20 color points.

## Small things for scattering: mushrooms, shells, stones

- **Economical:** up to 300 triangles, one material. The map quickly holds hundreds of them.
- **Small groups** (3 to 5 mushrooms) in one model look fuller than single ones.
- Set the **view distance** (*Sichtweite*) in the type; 60 m are enough for flowers. Switch off *Auto Kollision* for flowers.

## Monsters for spawn zones

- **Required:** The scene has a 3D node as its root, ideally `CharacterBody3D`. Scripts and animations are kept here.
- **Required:** Origin between the feet. For swimmers, at the height of the waterline.
- **Required:** It moves by itself. The zone only takes care of appearing and disappearing.
- **Territory:** `global_position` in `_ready()` is the place where it appeared. Let it wander around that, otherwise it leaves the zone.
- **Facing direction** is set randomly by the zone.
- **Swimmers:** mark them as *water* and set *Space Needed* to the swimming radius so that they do not bump into the shore.
- **Triangles:** up to 10,000, because 10 to 20 are often visible at the same time.

## Jetties and bridges

- **Required: its own collision** with a level walking surface. The add-on does not add anything here, because railings would otherwise block the way.
- **Short pieces of 1 m** that end flush on both sides. Any length is put together from them, and in curves they bend along.
- **Walking direction:** Pieces are usually wider than they are long. Up to a size of 4 m the add-on takes the shorter side. If the model lies crosswise, choose X or Z under **Lengthwise** in the toolbar.
- **Walking surface at a height of 0 to 0.06 m** above the origin. For jetties the origin is 0.2 m above the water, for bridges it is on the ground at both ends. This way there is no step.
- **Railings** only at the sides, with their own narrow collision. Leave at least 1.5 m of space between them.
- **Centered crosswise** on the origin.

**Jetties**
- *Floats* is on: the model lies just above the water, and on the ground on land.
- Extend **posts** 1 to 1.5 m downward; they disappear in the water.

**Bridges**
- *Schwimmt* and *Spans* are on: the bridge runs straight from one end to the other, no matter how deep it is below. If the ground in between is higher, it lies on top of it.
- **Arch** (*Woelbung* in the inspector) raises the middle, as a fraction of the length. 4 to 8% look natural; from about 15% the start becomes too steep for many characters.
- Build the **underside** too: beams or masonry 0.3 to 0.8 m deep, as it is visible from the bank.
- **No pillars in the piece.** They would repeat every meter. Place them below as a separate scene.
- **Along the arch** the pieces are joined at a slight angle. Sides that reach far down gape a little there.
- Models to follow: `models/bridge_wood.tscn` and `models/bridge_stone.tscn` in the add-on.

## Collision

If there is no shape of its own, the add-on adds a simple one: chains get a box of the model's size, single objects a cylinder at the trunk. You can switch this off for each type with *Auto Collision*, for example for bushes you can walk through.

This is how you create your own shapes:
- **In Godot:** a scene with `StaticBody3D` and `CollisionShape3D`. Box, cylinder and capsule are the fastest.
- **In Blender:** give a simple object the suffix `-colonly` (collision only) or `-convcolonly` (convex).

It is best to make hedges and fences higher than your character can jump.

## Textures for roads, paths and grounds

**Required**
- **Seamlessly tileable** in both directions.
- **Square.** Other formats are distorted.
- **Color** as the basis. The terrain does not use roughness maps.
- **No running direction.** The texture lies on the map from above and does not turn with the road. Center lines, lanes or rails are therefore not possible. Planks and slabs are, but they point in the same direction everywhere.

**Recommended**
- **1024 × 1024 pixels** for 2 m. 512 is enough for calm grounds, more than 2048 is not worth it.
- **No shadows or highlights** in the texture; the light comes from the scene.
- **Even:** Conspicuous spots or single flowers repeat visibly.
- **Motif matching the tile:** With a 2 m tile and 1024 pixels, a paving stone 25 cm wide is 128 pixels wide.
- Leave out **transparency**; it is ignored.

**Normal map and height map** (optional)
- **Naming:** `name_color`, `name_normal` and `name_height` in the same folder are recognized together. `_albedo`, `_nor` and `_disp` work too.
- **Normal map in OpenGL format:** Green points up. With DirectX maps, bumps look like dents; in that case switch on *Invert Y* in the import settings.
- **Height map:** grayscale, bright is up. It controls the parallax effect. Soft transitions look better than hard steps.
- **Same tiling** as the color texture. Internally, both are scaled down to 512 × 512 pixels.
- **Without both**, the brightness of the color texture counts. This works well for light stones with dark joints and badly for dark stones with light joints.

**Textures for slopes**
- The same applies as for grounds: square and seamlessly tileable.
- **The top of the image is the top of the wall.** So layers and streaks may have a direction here.
- **Large tiles:** 6 to 10 m with large shapes. Small tiles repeat visibly on high walls.
- **No joints** all around each surface, otherwise the rock looks like masonry.
- **1024 × 1024 pixels.** The add-on converts other sizes to this.

The add-on switches on mipmaps by itself when you choose a texture. You set tile size (0.5 to 16 m), edge and curb in the toolbar. For each look, 16 custom roads and grounds are possible, plus 24 custom textures for slopes. The first eight roads and grounds keep their full resolution; from the ninth on, the add-on converts them to 1024 × 1024 pixels.

## Music for areas

- **Required:** `.ogg`, `.mp3` or `.wav`, imported by Godot.
- **Recommended:** Ogg Vorbis, much smaller than WAV for long pieces.
- **Loop:** Switch on *Loop* in the import settings, then the end runs seamlessly into the beginning. Without *Loop*, the piece starts again by itself after it ends, and you may hear a short gap.
- **Mix at a similar loudness.** The *Volume* slider evens out small differences for each area.

## For comparison

Measured on models from a real game project, all of which work:

| Model | Size (W × H × D) | Triangles | Materials |
| --- | --- | --- | --- |
| Hedge in a wooden planter | 1.10 × 1.30 × 2.05 m | 15,728 | 6 surfaces in 2 meshes |
| Fence | 2.07 × 0.97 × 0.14 m | 616 | 1 |
| Broadleaf tree | 3.61 × 5.01 × 3.44 m | 2,356 | 4 |
| Ten conifers | 1.8 to 4.9 m wide, 2.6 to 7.5 m high | 5,830 to 15,748 | 1 |

The fence is a good example to follow. For long rows, the hedge could be more economical: fewer triangles and at most two materials.

## Checklist before exporting

- [ ] Transforms applied, size in meters is correct
- [ ] Bottom edge at height 0, origin centered
- [ ] Slope plant: +Z points away from the slope, roots reach toward −Z into the rock
- [ ] Chain: ends are flush, nothing sticks out
- [ ] At most two materials, triangles within limits
- [ ] Preview image is next to the model and has the same name
- [ ] Jetty, bridge: 1 m long, walking surface at height 0, own collision
- [ ] Grass: one whole tuft, at most 200 triangles, one material
- [ ] House, gate: a TerrainConnector at every spot where something should attach, arrow pointing outward
- [ ] Collision present, or the automatic one is wanted
- [ ] Texture: square, seamless, without direction and shadows
