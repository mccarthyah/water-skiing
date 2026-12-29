shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// No framebuffer copies for drawn styles or low-resolution devices.
#include "water_surface.gdshaderinc"
