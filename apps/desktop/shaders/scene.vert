// SPDX-License-Identifier: MPL-2.0
layout(location=0) in vec3 position;
layout(location=1) in vec2 uv;
layout(location=2) in vec3 normal;
layout(location=3) in vec3 right;
layout(location=4) in vec3 up;
layout(location=5) in vec3 forward;
layout(location=6) in vec3 origin;
layout(location=7) in vec4 color;
#ifdef VULKAN
layout(set=1,binding=0) uniform Camera {vec4 u[8];};
#define OUT(i) layout(location=i) out
#else
uniform vec4 u[8];
#define OUT(i) out
#endif
OUT(0) vec2 coord;
OUT(1) vec3 surface;
OUT(2) vec4 tint;
OUT(3) vec4 lightSpace;
OUT(4) vec4 view;
OUT(5) vec3 world;
OUT(6) vec3 atmosphere;
OUT(7) vec4 solar;
OUT(8) vec4 weather;
OUT(9) vec3 aperture;
void main() {
    solar = u[6].w > 0.0 ? u[5] : vec4(-0.52,0.76,0.39,0.0);
    weather = u[6];

    mat3 basis = mat3(right, up, forward);
    atmosphere = u[4].xyz;
    world = origin + basis * position;
    surface = basis * normal;
    tint = color;
    coord = uv;
    if (color.a < 0.0) {
        coord = (world.xz - color.xy) * color.z;
        coord.y = 1.0 - coord.y;
    }
    vec3 p = world - u[0].xyz;
    float q = dot(p.xz, u[1].xy);
    float z = q * u[1].w - p.y * u[1].z;
    vec2 screen = vec2(dot(p.xz, u[1].yx * vec2(1,-1)), p.y*u[1].w + q*u[1].z);
    gl_Position = vec4(screen*u[2].xy, (z-1.0)*1.00001, z);
    aperture = vec3(screen*u[4].w-u[7].yz*z, u[7].w*z);
    vec2 plane = world.xz - world.y*solar.xz/max(solar.y,0.24);
    vec2 st = (plane-u[3].xy)*u[3].z;
    lightSpace = vec4(st, 0.5-(world.y-u[3].w)/4096.0, u[2].z);
    view = vec4(z, u[7].x, u[0].w, u[2].w);
    if (u[7].x > 0.0) gl_Position = vec4(st*2.0-1.0,lightSpace.z,1);
    if (color.a == 0.0) {
        vec2 ray = position.xy / u[2].xy;
        float horizon = u[1].w+ray.y*u[1].z;
        world = vec3(ray.x*u[1].y+horizon*u[1].x, ray.y*u[1].w-u[1].z, horizon*u[1].y-ray.x*u[1].x);
        gl_Position = vec4(position.xy, 0.999999, 1.0);
    }
#ifdef VULKAN
    lightSpace.y = 1.0-lightSpace.y;
#else
    gl_Position.z = 2.0*gl_Position.z - gl_Position.w;
#endif
}
