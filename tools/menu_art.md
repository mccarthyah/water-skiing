# Menu art

## [Whitewater illustrations](../assets/menu/whitewater.png)

Built-in image generation produced this three-row sheet with the following prompt.

```text
Portrait 2:3 sprite atlas for an original arcade river sports game. Exactly THREE full-bleed 2:1 panoramic illustrations stacked vertically in three equal-height rows, edge to edge. No borders, gutters, type, letters, words, logos or interface. Each row is a stand-alone menu banner. Bold vintage action sports poster art, thick navy ink outlines, dramatic angular cel shading, saturated colours, stylish graphic white splashes, energetic foreshortening, crisp large silhouettes readable at small size. Mountain river gorge with evergreen trees, boulders, whitewater rapids, turquoise and deep cobalt water. Keep subjects centered, comfortably within each row. All paddlers are adults in helmets and life vests.
TOP THIRD ONLY: Dramatic vivid coral and orange sunrise behind a thundering whitewater cascade through dark boulders in the center, TWO big yellow paddle blades on black shafts crossing in an X in front of the rushing water, graphic white spray, no people or boats.
MIDDLE THIRD ONLY: blue sky, golden sun, a bright red inflatable whitewater raft with four adult paddlers wearing gold helmets paddling hard down a wave toward us, single blade paddles, three quarter front view, spray.
BOTTOM THIRD ONLY: lime and mint sky, yellow sun, a single adult in a blue helmet and orange vest in a short bright yellow whitewater kayak carving toward us across a huge surge of rapids with a black double ended paddle with orange blades, dynamic close-up. No other boats.
```

The home screen uses the [New Game trophy](../assets/menu/new_game.png)
and the lower two mode illustrations. The [app icon](../icon.svg) uses
vector paths for a slalom skier, sun and spray. Godot exports the browser
and Apple touch icons from this SVG.

## New Game illustration

Built-in image generation produced the trophy banner with this prompt.

```text
Wide 2:1 horizontal full bleed illustration for an arcade water sports game's New Game button. An iconic oversized shining GOLD TROPHY CUP with big curled handles, a single raised five-point star embossed in its center, dark navy plinth, cyan ribbon streamers whipping horizontally out from both handles, thrusting up amid an explosion of stylized bright white lake spray, blue speed lines. The cup is centered, upright and fills most of the height with comfortable margin top and bottom. A colorful mountain lake at golden hour, layers of blue mountain silhouettes and navy evergreen trees far on both sides, tangerine-orange comic sunburst sky with golden yellow sun behind cup, vivid azure lake with graphic white wake arcing up on both sides. A red slalom buoy bobs in the lower left. Bold vintage action sports poster print, saturated color blocking, dramatic cel shading, dark inky navy outlines, clean angular shapes, sparkling glints, highly polished hand drawn arcade key art. Very readable silhouette and few large shapes that work when scaled to a small button. No typography, no words or letters or numbers, no people, no boats, no logo, no frame or button outline.
```

## Asset layout

Built-in image generation produced the mode and title sheets at 1774 × 887 and the additional gear sheet at 1024 × 1536. Godot imports all three with mipmaps. [MenuArt](../scripts/menu_art.gd) defines the regions, including small insets at the illustration seams. Update these regions if the layout changes. The [SVG controls](../assets/menu/icons.svg) are drawn by hand in 96 × 96 cells ordered by `MenuArt.Glyph`.

## [Mode illustrations](../assets/menu/modes.png)

Wakeboard and Water Ski share their illustrations with the gear picker. The lower row contains Free Ride and Practice. Labels and scores are live controls in [Hud](../scripts/hud.gd).

### Generation prompt

```text
Create one production game sprite atlas for an original arcade lake sports game. A WIDE LANDSCAPE 2:1 image. A perfect 2 by 2 grid of FOUR distinct full-bleed landscape illustrations, split precisely at horizontal and vertical center. Every quadrant fills its rectangle to the edge. NO gutters, no dividing lines, no frames, NO typography, NO letters, numbers, logos, words or interface anywhere. Each quadrant will become a separate 2:1 wide menu banner, so give each its own distinct saturated palette and clear iconic composition with the subject centered, fully within the middle 75% of each tile. Outstanding crisp, energetic, stylish illustrated arcade key art like bold vintage action-sports poster prints. Bold dark inky navy contours, chunky angular cel shading, heavily designed shapes, color blocking, dramatic foreshortening, graphic white arcs of water spray, sun rays and speed streaks. Clean modern professional hand-drawn vector illustration. Vibrant, beautiful and very readable at small sizes, not photographic, no 3D. All four are on mountain lakes.
TOP LEFT ONLY: blazing coral red and tangerine sunburst sky, yellow sun, blue water. An athletic adult wakeboarder in a black wetsuit, helmet, orange vest doing a spectacular aerial sideways grab off the water, knees tucked high, one broad single vivid yellow orange wakeboard strapped to both feet visible in foreground, one hand on board, other hand on a tow handle. Dynamic silhouette in the air against orange.
TOP RIGHT ONLY: sapphire cobalt and bright cyan sky. An athletic adult female WATER SKIER with a dark ponytail, yellow life jacket, mirrored shades, leaning very low to the side in a tight slalom turn, holding a handle connected to a taut towline exiting to the left. Two narrow parallel water skis, a red round slalom buoy, huge curling white rooster tail spray.
BOTTOM LEFT ONLY: a TEAL and mint green breathtaking alpine lake with layered forests, snowy mountains and yellow sun, a cool sleek white and dark blue inboard sport speedboat with a black wake tower, in front three-quarter view racing toward us, dynamic V-shaped white wake. Boat large in center, bow splashing, no skier.
BOTTOM RIGHT ONLY: purple and magenta alpine twilight, close-up still life of a colorful upright wakeboard with visible bindings, a pair of narrow turquoise water skis, a coiled bright golden tow rope with a triangular grip handle resting on a wooden pier by the water. Large equipment, no person.
Keep exactly 4 neatly aligned equal-size rectangular cells within this one image. Absolutely no text or lettering.
```

## [Title artwork](../assets/menu/titles.png)

The Tidal Boom title uses the lower sticker. The upper half preserves the original Wake Riders artwork.

### Generation prompt

```text
Create a polished arcade sports video game title wordmark sprite sheet. Wide landscape image with TRANSPARENT BACKGROUND, two completely separate long horizontal title stickers STACKED vertically one above the other with generous clear transparent space between. Each title is on ONE LINE spanning 90% of the width of the image; each is ~4.4 times wider than tall. EXACT text on TOP sticker: “WAKE RIDERS”. EXACT text on BOTTOM sticker: “TIDAL BOOM”. Those are the only two titles. Both use the identical style. Keep each logo fully contained in its own half, centered at 25% and 75% image height respectively with a clear gap. The two words of each logo are SIDE BY SIDE, same baseline, NOT stacked. These are alternative game logos, not a poster or interface.
Bold hand-lettered extremely legible heavy block capitals, right-leaning oblique chunky athletic action lettering with dynamic notches and subtle upward sweep. The first word of each sticker in brilliant white shading to ice blue near the bottom, second word bright golden yellow shading into hot orange near the bottom. Ink navy very thick outlines joined into one bold unified graphic, crisp stylized 3D extrusion shadows in darker blue, clean white die-cut outer keyline, a streak of vivid sky blue and teal wakes breaking into short white foam splashes sweeping just under and out to either side of the letters. Tight and compact splash, doesn't overpower the type. Crisp modern retro arcade aesthetic. Punchy, energetic and professional, neat vector-like graphic edges. Keep the words large, exact spelling and easy to read. No badge, no background shape beyond the letter outlines and small wake accent, no people, no surfboards, no stars, no mountains, no extra text or marks. Genuine transparent alpha behind both stickers.
```

## [Additional gear illustrations](../assets/menu/gear.png)

The three rows show single-ski slalom, kneeboarding and tubing in that order.

### Generation prompt

```text
A portrait 2:3 production game sprite sheet made of THREE separate full-bleed horizontal panoramic 2:1 illustrations, stacked vertically in EXACTLY THREE EQUAL HEIGHT ROWS edge-to-edge. Top third, middle third, bottom third. NO border, NO gaps, NO text or logos. Each row is a stand-alone banner for a different lake sport in an original arcade sports game. Match the style of bold vintage action-sports poster prints, dark inky navy outlines, strong angular cel shading, clean designed shapes, saturated colors, stylized white arcs of spray, dramatic perspective, sunny alpine lakes with pine trees and mountains. Exciting and crisp even when reduced. Each panel shows a different adult athlete in a life vest. Show the athlete AND the gear large and centered, fully inside each panel.
TOP ROW ONLY, gold and yellow sunburst sky and deep ultramarine lake. One male adult slalom water skier in blue vest and sunglasses leaning way over in a sharp carve past a red buoy on ONE SINGLE long narrow red slalom water ski. Both boots in a line, front and back, on ONE single ski. Both hands holding tow handle, rope exits left. 
MIDDLE ROW ONLY, turquoise teal sky and bright mint lake. A woman in a red life jacket doing a KNEEBOARD aerial, both knees together kneeling on top of a SHORT BROAD vivid lime green kneeboard, feet tucked behind, a padded black strap across her thighs, both hands gripping a silver tow handle, taut rope exiting frame to left. She is KNEELING on her knees, no standing.
BOTTOM ROW ONLY, vivid purple and pink sunset sky, dark blue sparkling water. Excited smiling adult man wearing sunglasses and red vest seated inside a large round inflated golden-yellow and orange donut-shaped TOWABLE TUBE with black handles and a navy stripe, gripping sides, legs forward over the front of the inflatable, tow line attached directly to tube front and exiting left. Huge wake. Keep to three equal height panels. No type anywhere.
```
