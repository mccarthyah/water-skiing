# Tidal Boom

Race a raft or kayak down whitewater, or try wakeboarding, water skiing,
kneeboarding and tubing on a simulated wake. Godot 4.8 runs in the
browser on phones (landscape) and desktop. Pick a water style on the main
menu or while paused, or press **V** to cycle during a ride. The game blends
between styles without restarting the run and saves your choice locally.

| Water | Look |
| --- | --- |
| Cartoon (default) | The original bright colours, cellular foam and glints |
| Cel-shaded | Bold blue bands, white arcs and outlined foam |
| Realistic | An alpine lake with forested banks, mountain reflections, wind ripples and sunlit shallows, tinted with real whitewater foam and river colour |
| Bioluminescent | Moonlit lake, glowing wakes and luminous course markers |

**Play:** https://mccarthyah.github.io/water-skiing/ (published on every push to
`main` or an `arena/**` branch; the latest push wins)

| Mode | Goal |
| --- | --- |
| New Game | Choose one of five rides and try to beat its high score. |
| Whitewater | Paddle a four-person raft or solo kayak down a 720 m course with 17 gates. |
| Free Ride | Choose any of the five rides, collect stars and hit ramps with no time limit. |
| Practice | Try all five rides without a timer or saved records. |

In New Game, wakeboard and kneeboard runs last two minutes. Land tricks,
launch off kickers and collect stars. Tubing has two minutes to bounce
through stars and across the wake. Both ski choices use the three-life
slalom course. Steer outside the marked buoys to score. A full pass
shortens the rope and speeds up the boat.

The single ski has inline bindings and turns more sharply than the pair.
The single ski and both buoy course setups use steering alone. Push into
a hard cut to throw a high fan of spray. The original shared ski record
stays with Water Skis, and Slalom Ski has its own record.
The kneeboard sits low and needs a full turn to land a spin forwards.
The seated tube drifts wider and bounces over wakes. Its tow line connects
to the inflatable, so the rider holds both side grips throughout the ride.

### Whitewater

Choose **Whitewater** from the main menu. Both races follow the same baked
river, but each run generates a different slalom line: the gates swing left
and right down the canyon like a real course, avoiding the boulders, so every
race takes a fresh route. The raft rolls less and takes longer to turn. The
kayak accelerates to a higher speed and turns quickly. Both craft launch at
3.6 m/s. Without paddling, the current carries you at up to 6 m/s and is
fastest down the drops. Look for slower water behind rocks and faster streams
along their sides. Brace to slow down, reduce sideways drift and soften
collisions.

Kayak gates are narrower than the raft's, so the solo paddler threads a
tighter line through the same flags. Pass between each pair of flags for 100
points. Consecutive gates raise the multiplier up to 5×. Hitting a rock or
missing a gate resets it. The paddle craft also leave a wake: a plume of foam
and a bow wave that the water shader carries downstream behind the hull.
Finish under the checkered banner to earn 25 points per second under two
minutes. You can still finish after two minutes. Each craft has its own record.

The water is rendered from the solved flow field and tinted with real
whitewater reference photos (foam detail and river colour baked by
`tools/make_water_tex.py`), so the rapids read as real churning water rather
than a flat blue surface.

## Controls

| | Touch | Keyboard |
| --- | --- | --- |
| Carve | Left thumb stick | Arrows or A / D |
| Jump | Hold JUMP to load, release to pop | Space |
| Spin / flip (after a jump or kicker) | Stick sideways / up and down | Arrows or WASD |
| Grab | Hold GRAB in the air | Shift |
| Tube bounce | Hold BOUNCE and release | Hold Space and release |
| Tighter tube turns | Hold BRACE while steering | Hold Shift while steering |
| Whitewater steering | Left thumb stick | Left/right arrows or A / D |
| Paddle faster | Hold PADDLE | Hold Space |
| Brace in rapids | Hold BRACE | Hold Shift |
| Pause | II button | P or Esc |
| Switch water style | Water selector on the main or pause menu | V, including mid-ride |

Let go of the stick before landing and the rider lines up the board.

## How the water works

### Whitewater flow

The races run down their own canyon, 14 to 23 m wide, which falls about 52 m
from start to finish. A drop leads into each gate, with gentler water below
it. Broken rock is piled along both shores and into the water, with pines
higher up, and 182 boulders stand in the river. The land stays
level, so you can see the river fall away between the walls. The tow rides keep the wide lake-like river.

The canyon has a simulated bed with a winding deep channel, shallow margins,
gravel bars, ledges and cobbles. The bed stays uneven in the gentler reaches
to break up flat, glassy water. On a 0.5 m grid, `tools/river_flow.cpp` solves the
two-dimensional shallow-water equations with the local downhill grade and
solid boundaries at the canyon walls and race rocks. The launch uses a
uniform approach flow with bottom drag balancing gravity. Farther downstream,
shallow water experiences more drag from bed roughness. A fast stream can slow
and deepen in a hydraulic jump. Compression, shear and steep wave fronts
generate foam that the current carries downstream.

The fixed course is simulated offline. `assets/rapids.res` stores the rocks,
the river's level and width at each metre, water depth, wave height relative
to that level, both components of velocity and foam. `scripts/canyon.gd`
builds the banks from the same level and width, and the game bends the map
along the course. The fall and wave heights are both scaled to 55% for
display, preserving the direction of slopes. The current pushes the craft
forward and sideways. Paddling and collisions affect the craft without
changing the stored river flow.

The solved waves hold their places, as standing waves do. `Rapids.heave()` adds
moving chop on top, up to about half a metre in the fastest water. The hull and the
water shader use the same formula, so keep the two copies identical.

To change the descent, width, bed or rock layout, edit `tools/bake_rapids.gd` and rebuild
the resource from the project root after importing the project in Godot.
Create the `build` directory first if needed. On Windows the compiler
output should be `build/river_flow.exe`.

```sh
g++ -std=c++17 -O3 -fno-math-errno tools/river_flow.cpp -o build/river_flow
godot --headless --path . --script res://tools/bake_rapids.gd
```

### Rocks, boats and paddlers

`tools/bake_rocks.gd` splits blocks along fracture and bedding planes and
wears down their edges. It writes four shapes at three levels of detail to
`assets/rocks.res`, and a tiling map of stone grain and stains to
`assets/stone.res`. `shaders/rock.gdshader` projects that map from three
sides, adds lichen, and darkens the stone near the waterline. The shores and
the river boulders share both. Distant rocks use fewer triangles.

```sh
godot --headless --path . --script res://tools/bake_rocks.gd
```

`scripts/paddle_craft.gd` builds the raft, the creek boat and their paddles.
`scripts/paddler.gd` seats the realistic athlete in them, recolours each
person's kit, and bends their arms to follow the paddle.

### Tow rides

`scripts/wave_field.gd` solves a linear dispersive (Boussinesq-type) wave
equation on an 80 x 72 grid that travels with the boat. The hull is a pressure
footprint; the V-shaped wake comes out of the solver. The rider and board push
back on the same water. The rider's lift, the wake ramps and the water shader all
read this one height field, so what you see is what you ride. It is a height
field, so waves cannot curl over. The renderer samples halfway between grid
points across the wake and adds small ripples along the crests. Foam scales
with the wake height for the chosen gear and speed, so even a small ski wake
has two visible breaking edges. Spray and propeller wash spread from the stern
and fade into streaks behind the boat.

In `scripts/spray_sheet.gd`, sideways slip determines which rail
throws spray. A short history of the rider's path forms a sheet that thins
and breaks into droplets as it falls.

The rider (`scripts/rider.gd`) is a point mass with hull lift along the local
water slope, fin grip across the board, drag, and a stiff rope that can only pull.

## How it is lit

One sun (`Game.SUN_DIR`, `SUN_COLOR`, `SUN_ENERGY`) lights everything, and the
same direction puts the disc in the sky, so the light comes from the sun you can
see. `DirectionalLight3D` in `Game._build_sun()` casts the shadows; the water
shader computes the same lighting from the height field's analytic normals, plus
sky fill, sun glints and a fresnel term at grazing angles, and breaks foam on
the steep lip of each wave. Models use lit materials with vertex colours as
albedo and an ink outline on top (`scripts/toon.gd`), and the lofted hulls and
ramps are smooth-shaded so the light travels over them.

All four styles share the same height field and foam. The shader in
`shaders/water_surface.gdshaderinc` blends the active styles. Realistic
uses a small mirrored camera for the shore, boat and rider. It also samples
screen colour and depth for submerged objects and approximates refracted
sunlight on a sandy bed along the banks. Below 70% render scale it keeps
the sky reflection and skips the mirror and screen copies.

`scripts/alpine_lake.gd` builds the Realistic landscape the first time you
select it. Distant ridges stay on the horizon while the pines, reeds and
boulders move with the banks. The other styles keep the original scenery.
Both landscapes follow the same winding river. The boat follows the bends
automatically, so you can focus on carving as the channel narrows and widens.
Tune the route and bank widths in `scripts/scenery.gd` with `_center` and
`_bank`. The water shader samples the same bank positions for the shallows.

Realistic also swaps in the timber lodge, sport towboat, floating ramp and
adult rider models. The changes happen halfway through the water transition.
Both riders share the joint solver in `scripts/rider_model.gd`. Ramp panels
follow the same height curve as the launch physics in `scripts/course.gd`.
`scripts/model_mesh.gd` combines the details on each rigid part into one mesh.

## Performance

The simulation is light enough for single-threaded GDScript on a phone.
Measured on the web build:

- **Wave solver:** ~0.85 ms per full step. The step is split into three
  stages spread across the frames between boat-cell advances, so a frame
  only runs the stage it is due.
- **Full simulation:** ~0.5 ms per tick at 60 Hz (`?mode=wake&bot=1&skip=40`
  prints `Simulation: X ms per tick` in the browser console).
- **Export size:** ~37 MB total; `index.pck` ~5 MB (the menu art is imported
  lossy), `index.wasm` ~31 MB.

The solver packs four 20-column strips into the lanes of a `Vector4` and
solves them together, and the GPU unpacks the same layout, so uploads need no
conversion. Moving with the boat is a lossless one-row array shift. Shadows
are the one expensive part, so `Game._tune_resolution()` drops the 3D render
scale first and then turns the sun's shadows off entirely on devices that
cannot hold 48 fps. The Realistic water's mirrored SubViewport is disabled
below 70% render scale.

### Editing the Realistic rider

Godot imports `assets/athlete.glb` directly. The 15-bone skin uses vertex
colours and three materials. `scripts/athlete.gd` drives the bones from the
rider's current stance, board positions and tow line. The equipment and
handle remain separate so the same rig works with all five rides.
`scripts/tow_gear.gd` builds the single ski, kneeboard and tube.

To regenerate the model from source, run the following from the project
root with Blender 5.3 on your path. It overwrites the GLB and writes an
editable `build/athlete.blend`. Save manual Blender edits separately before
regenerating. Keep the bone names, rest pivots and skin weights when
exporting edits to glTF.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/build_athlete.py
```

The [Wobble FX water lab](https://github.com/dxu/wobble-fx/tree/main/stylized-water)
inspired the style transitions, surface patterns and spray.

Good places to start tuning:

- Wake size: `Game.WAKE_BOARD` and `Game.WAKE_SKI`; boat speed: `Game._set_boat()`
- Light and shadows use `Game.SUN_DIR`, `SUN_COLOR`, `SUN_ENERGY` and `SKY_AMBIENT`. Tune foam and water colours in `shaders/water_surface.gdshaderinc`.
- Gear and handling parameters are defined alongside `Rider.Gear` in `scripts/rider.gd`.
- Pop, spin and flip speed, landing tolerance: top of `rider.gd`, `_ride()`
- Rope lengths: `Game.ROPES`; buoy width and kicker shape: top of `course.gd`

## Develop

Open the folder in Godot 4.8, or from a shell:

    godot --headless --path . --import
    godot --headless --path . --script res://tests/physics_test.gd
    mkdir -p build/web && godot --headless --path . --export-release Web

`tools/godot/web_nothreads_release.zip` is the single-threaded 4.8 web template
the export uses. Single-threaded matters: GitHub Pages cannot send the headers
that threaded builds need.

Debug links use `?mode=new|free|practice` and `&gear=board|ski|slalom|knee|tube`.
Whitewater races use `?mode=raft` or `?mode=kayak`.
The older `?mode=wake` and `?mode=slalom` links still work.
Use `&bot=1` for autopilot and `&skip=20` to fast-forward 20 seconds.
