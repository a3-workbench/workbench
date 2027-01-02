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
IN(7) vec4 solar;
IN(8) vec4 weather;
IN(9) vec3 aperture;
layout(location=0) out vec4 pixel;

float hash(vec2 p) {
    vec3 h = fract(p.xyx*vec3(.1031,.1030,.0973));
    h += dot(h,h.yzx+33.33);
    return fract((h.x+h.y)*h.z);
}

float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}

vec3 horizonColor(float day, float dusk) {
    return mix(vec3(.055,.082,.15),vec3(.74,.81,.85),day)
        + dusk*vec3(.24,.025,-.085)*(1.0-solar.w);
}

vec3 skyColor(vec3 ray,float day,float dusk) {
    float h = max(0.0,ray.y);
    float facing = max(0.0,dot(ray,solar.xyz));
    vec3 top = mix(vec3(.012,.021,.066),vec3(.21,.46,.74),day);
    vec3 sky = mix(horizonColor(day,dusk),top,sqrt(h));
    sky += vec3(1,.65,.28)*dusk*pow(facing,10.0)*.65;
    sky += vec3(1,.87,.63)*day*(pow(facing,200.0)*.32+smoothstep(.99995,.99999,facing));
    vec2 uv = ray.xz/(h+.09);
    sky += (1.0-day)*smoothstep(.9985,1.0,hash(floor(uv*360.0)))*.45*smoothstep(.1,.5,h);
    vec2 p = 2.6*uv+vec2(weather.z,0);
    float field = .53*noise2(p)+.26*noise2(p*2.1)+.14*noise2(p*4.4)+.07*noise2(p*9.2);
    float density = smoothstep(.68,.86,field+solar.w*.65)*smoothstep(.0,.14,h);
    vec3 clouds = mix(vec3(.10,.13,.21),vec3(.99,.98,.96),day);
    clouds += dusk*vec3(.32,.08,-.04);
    clouds *= 1.1-.37*solar.w-.24*weather.y-.17*field;
    return mix(sky,clouds,density);
}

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
    float day = smoothstep(-.18,.23,solar.y);
    float dusk = 1.0-smoothstep(.02,.32,abs(solar.y));
    if (tint.a == 0.0) {
        if (view.y > 0.0) discard;
        vec3 sky = skyColor(normalize(world),day,dusk);
        pixel = vec4(view.z > 0.5 ? vec3(0.035,0.21,0.25) : sky,1);
        return;
    }
    // Use the same cut plane for the color and shadow passes.
    if (tint.a > 1.5 && world.y > atmosphere.z) {
        if (aperture.z <= 0.0) discard;
        float rim = smoothstep(.72,1.0,length(aperture.xy)/aperture.z);
        if (rim < 1.0 && rim <= hash(floor(gl_FragCoord.xy))) discard;
    }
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
    float sun = dot(n,solar.xyz);
    float diffuse = ground ? max(0.0,sun) : abs(sun);
    float direct = sunlight(diffuse);
    vec3 albedo = base.rgb * (ground ? vec3(1.0) : tint.rgb);
    vec3 ambient = mix(vec3(0.40,0.39,0.37),vec3(0.62,0.67,0.74),0.5+0.5*n.y);
    float strength = smoothstep(.0,.25,solar.y)*(1.0-.86*solar.w);
    vec3 beam = mix(vec3(.88,.37,.14),vec3(.66,.60,.53),smoothstep(.04,.52,solar.y));
    ambient *= mix(vec3(.18,.26,.45),vec3(1.0),day);
    vec3 rgb = albedo * (ambient + beam*strength*diffuse*direct);
    if (ground && world.y <= 0.01 && view.z == 0.0) {
        if (tint.a < -2.5) discard;
        rgb = albedo*(0.88+0.12*direct)*mix(vec3(.11,.2,.32),vec3(1.0),day);
    }
    if (!ground && base.a < 0.95) rgb += albedo * 0.13;
    vec3 haze = horizonColor(day,dusk);
    float extinction = atmosphere.x + weather.x*weather.x*.014 + weather.y*.0016;
    if (view.z > 0.5) {
        haze = vec3(0.035,0.21,0.25);
        extinction = 0.019;
        rgb *= vec3(0.55,0.91,0.96);
    }
    pixel = vec4(mix(haze,rgb,exp(-extinction*max(0.0,view.x))),coverage);
}
