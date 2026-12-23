/// A snowy night with an occasional worn-tape glitch.
///
/// Designed to be kind to the tube: the picture is dark, everything in it moves,
/// and glitches displace the image without changing its brightness, so nothing
/// flashes.
let winterSceneShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct SceneUniforms {
    float time;
    float opacity;
    float light;
};

struct SceneVaryings {
    float4 position [[position]];
    float2 uv;
};

vertex SceneVaryings sceneVertex(uint id [[vertex_id]]) {
    float2 uv = float2(id & 1, id >> 1);
    SceneVaryings out;
    out.position = float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1);
    out.uv = uv;
    return out;
}

static float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float noise(float2 p) {
    float2 cell = floor(p);
    float2 f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(cell), hash(cell + float2(1, 0)), f.x),
               mix(hash(cell + float2(0, 1)), hash(cell + float2(1, 1)), f.x), f.y);
}

static float3 aurora(float2 p, float time) {
    float3 light = 0;
    for (int i = 0; i < 3; i++) {
        float center = 0.2 + 0.07 * i + 0.16 * (noise(float2(p.x * 1.6 + i * 7, time * 0.12)) - 0.5);
        float above = center - p.y;
        // Sharp lower edge, long fade upward.
        float curtain = above > 0 ? exp(-above * 9) : exp(above * 45);
        float rays = 0.5 + 0.5 * noise(float2(p.x * 14 + i * 3 + time * 0.3, time * 0.25));
        light += curtain * rays * mix(float3(0.02, 0.3, 0.17), float3(0.17, 0.08, 0.3), i * 0.5);
    }
    return light;
}

// Rolling hills lined with pines, one layer of parallax per call.
static float hills(float2 p, float time, float base, float speed, float scale, float seed) {
    float x = p.x + time * speed;
    float ground = base - 0.09 * noise(float2(x * 2.2, seed));
    float column = x * scale;
    float size = hash(float2(floor(column), seed));
    float offset = abs(fract(column) - 0.5) * 2;
    float height = size > 0.3 ? (0.5 + size) * 1.5 / scale : 0;
    float tiers = 0.12 * fract((ground - p.y) * scale * 3);
    float tree = height * saturate(1 - offset * 1.5 - tiers);
    return smoothstep(-0.003, 0.003, p.y - (ground - tree));
}

static float snow(float2 p, float time) {
    float amount = 0;
    for (int i = 0; i < 5; i++) {
        float scale = 7 + i * 4;
        float2 q = p * scale;
        q.y -= time * (1.5 + 0.25 * i);
        q.x += sin(time * 0.4 + i * 1.7) * 0.6 + i * 3.1;
        float2 cell = floor(q);
        float2 jitter = float2(hash(cell + i), hash(cell + 31 + i)) - 0.5;
        // At least two scan lines tall, so flakes do not flicker.
        float radius = 0.06 + 0.012 * i;
        float distance = length(fract(q) - 0.5 - jitter * 0.7);
        float present = step(0.45, hash(cell + 67 + i));
        amount += present * (1 - smoothstep(radius * 0.4, radius, distance)) * (0.75 - 0.1 * i);
    }
    return min(amount, 0.8);
}

static float3 winter(float2 p, float time) {
    float3 color = mix(float3(0.012, 0.02, 0.07), float3(0.05, 0.08, 0.17), p.y);
    color += aurora(p, time);
    color = mix(color, float3(0.085, 0.13, 0.22), hills(p, time, 0.72, 0.008, 14, 3));
    color = mix(color, float3(0.05, 0.08, 0.15), hills(p, time, 0.84, 0.018, 9, 11));
    color = mix(color, float3(0.015, 0.03, 0.065), hills(p, time, 1.0, 0.035, 5, 23));
    return color + snow(p, time) * float3(0.85, 0.93, 1);
}

fragment float4 sceneFragment(SceneVaryings in [[stage_in]], constant SceneUniforms &u [[buffer(0)]]) {
    // The signal fills a 4:3 tube whatever its own shape is.
    float2 p = float2(in.uv.x * 4 / 3, in.uv.y);

    // Every nine seconds some bands of the picture slip sideways for a moment.
    float cycle = fmod(u.time, 9.0);
    float strength = smoothstep(0.0, 0.3, cycle) * (1 - smoothstep(1.2, 1.7, cycle));
    float band = floor(p.y * 22);
    float beat = floor(u.time * 2.5);
    float slips = step(0.55, hash(float2(band + 7, beat)));
    p.x += strength * slips * (hash(float2(band, beat)) - 0.5) * 0.16;
    p.x += strength * 0.004 * sin(p.y * 90 + u.time * 6);

    float split = 0.012 * strength;
    float3 color = float3(winter(p + float2(split, 0), u.time).r,
                          winter(p, u.time).g,
                          winter(p - float2(split, 0), u.time).b);
    return float4(saturate(color) * u.light * u.opacity, u.opacity);
}
"""
