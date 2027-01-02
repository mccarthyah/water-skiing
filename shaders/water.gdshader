shader_type spatial;
// Drawn once, after the solid scene. A depth prepass moves this many vertices
// by a rounding error, and rejects patches of the surface when it is shaded.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_always;

// No framebuffer copies for drawn styles or low-resolution devices.
#include "water_surface.gdshaderinc"
