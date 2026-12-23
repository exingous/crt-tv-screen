/// Compiled at launch, which keeps the project buildable without Xcode.
let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float4 rect;        // Picture edges in clip space: left, top, right, bottom.
    float2 footprint;   // Size of one TV sample in texture coordinates.
    float flicker;
    float saturation;
};

struct Varyings {
    float4 position [[position]];
    float2 uv;
};

vertex Varyings pictureVertex(uint id [[vertex_id]], constant Uniforms &u [[buffer(0)]]) {
    float2 uv = float2(id & 1, id >> 1);
    Varyings out;
    out.position = float4(mix(u.rect.xy, u.rect.zw, uv), 0, 1);
    out.uv = uv;
    return out;
}

// Interlaced video draws odd and even lines in turn, so detail one line tall
// blinks at half the field rate. Spreading each line over its neighbors, up to
// a 1:2:1 blend, makes both fields carry it.
fragment float4 pictureFragment(Varyings in [[stage_in]],
                                constant Uniforms &u [[buffer(0)]],
                                texture2d<float> source [[texture(0)]],
                                texture2d<float> dimming [[texture(1)]]) {
    constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
    const int columns = 4;
    const int rows = 12;

    float spread = 2 * u.flicker;
    float reach = (1 + spread) / 2;
    float slope = max(min(1.0, spread), 0.001);

    float3 sum = 0;
    float total = 0;
    for (int y = 0; y < rows; y++) {
        float line = ((y + 0.5) / rows * 2 - 1) * reach;
        float weight = saturate((reach - abs(line)) / slope);
        for (int x = 0; x < columns; x++) {
            float column = (x + 0.5) / columns - 0.5;
            float2 uv = in.uv + float2(column, line) * u.footprint;
            sum += weight * source.sample(linearSampler, uv).rgb;
        }
        total += weight * columns;
    }

    // Interpolation between blocks gives dimmed areas soft edges.
    float3 color = sum / total * dimming.sample(linearSampler, in.uv).r;
    float luma = dot(color, float3(0.299, 0.587, 0.114));
    return float4(saturate(mix(float3(luma), color, u.saturation)), 1);
}
"""
