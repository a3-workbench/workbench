// SPDX-License-Identifier: MPL-2.0
#ifdef VULKAN
layout(set=2,binding=0) uniform sampler2D tex;
layout(set=2,binding=1) uniform sampler2D shadowMap;
#define IN(i) layout(location=i) in
#else
uniform sampler2D tex;
uniform sampler2D shadowMap;
#define IN(i) in
#endif
IN(0) vec2 coord;
IN(1) vec3 surface;
IN(2) vec4 tint;
IN(3) vec4 lightSpace;
IN(4) vec4 view;
IN(5) vec3 world;
IN(6) vec3 atmosphere;
layout(location=0) out vec4 pixel;

float sunlight(float incidence) {
    vec2 edge = min(lightSpace.xy, 1.0-lightSpace.xy);
    float d = min(edge.x,edge.y);
    if (lightSpace.w <= 0.0 || d <= 0.0) return 1.0;
    // Account for the height change across the filter footprint on sloping faces.
    float slope = sqrt(max(0.0,1.0-incidence*incidence))/max(0.12,incidence);
    float bias = (0.03 + view.w*min(5.0,0.5+1.6*slope))/4096.0;
    float lit = 0.0;
    for(int i=-1; i<=1; i++) for(int j=-1; j<=1; j++) {
        vec2 uv = lightSpace.xy + vec2(i,j)*lightSpace.w;
        lit += step(lightSpace.z-bias,texture(shadowMap,uv).r);
    }
    return mix(1.0,lit/9.0,smoothstep(0.0,0.08,d));
}
void main() {
    if (tint.a == 0.0) {
        if (view.y > 0.0) discard;
        float height = max(0.0,normalize(world).y);
        vec3 sky = mix(vec3(0.74,0.81,0.85),vec3(0.26,0.51,0.76),sqrt(height));
        pixel = vec4(view.z > 0.5 ? vec3(0.035,0.21,0.25) : sky,1);
        return;
    }
    // Use the same cut plane for the color and shadow passes.
    if (tint.a > 1.5 && world.y > atmosphere.z) discard;
    bool ground = tint.a < 0.0;
    if (ground && view.y > 0.0 && tint.a < -1.5) discard;
    if (ground && (min(coord.x,coord.y)<0.0 || max(coord.x,coord.y)>1.0)) discard;
    vec4 base = texture(tex,coord);
    float coverage = 1.0;
    if (!ground && view.y == 0.0 && atmosphere.y > 1.0) {
        coverage = smoothstep(0.19,0.71,base.a);
        if (coverage == 0.0) discard;
    } else if (base.a < 0.4) discard;
    if (view.y > 0.0) { pixel = vec4(0); return; }
    vec3 n = surface*inversesqrt(max(dot(surface,surface),0.000001));
    float sun = dot(n,normalize(vec3(-0.52,0.76,0.39)));
    float diffuse = ground ? max(0.0,sun) : abs(sun);
    float direct = sunlight(diffuse);
    vec3 albedo = base.rgb * (ground ? vec3(1.0) : tint.rgb);
    vec3 ambient = mix(vec3(0.40,0.39,0.37),vec3(0.62,0.67,0.74),0.5+0.5*n.y);
    vec3 rgb = albedo * (ambient + vec3(0.65,0.58,0.47)*diffuse*direct);
    if (ground && world.y <= 0.01 && view.z == 0.0) {
        if (tint.a < -2.5) discard;
        rgb = albedo*(0.88+0.12*direct);
    }
    if (!ground && base.a < 0.95) rgb += albedo * 0.13;
    vec3 haze = vec3(0.74,0.81,0.85);
    float extinction = atmosphere.x;
    if (view.z > 0.5) {
        haze = vec3(0.035,0.21,0.25);
        extinction = 0.019;
        rgb *= vec3(0.55,0.91,0.96);
    }
    pixel = vec4(mix(haze,rgb,exp(-extinction*max(0.0,view.x))),coverage);
}
