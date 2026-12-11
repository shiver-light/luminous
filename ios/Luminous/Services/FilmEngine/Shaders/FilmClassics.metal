#include <metal_stdlib>
using namespace metal;

static inline float hash12(float2 p, uint seed) {
    uint3 q = uint3(uint(p.x) ^ seed, uint(p.y) ^ (seed * 0x9E3779B9u), seed ^ 0x85EBCA6Bu);
    q = q * uint3(0x27d4eb2du, 0x165667b1u, 0x9e3779b1u);
    uint h = q.x ^ q.y ^ q.z;
    h ^= h >> 15;
    h *= 0x85ebca6bu;
    h ^= h >> 13;
    return float(h & 0x00FFFFFFu) / float(0x01000000u);
}

static inline float valueNoise(float2 p, uint seed) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i + float2(0.0, 0.0), seed);
    float b = hash12(i + float2(1.0, 0.0), seed);
    float c = hash12(i + float2(0.0, 1.0), seed);
    float d = hash12(i + float2(1.0, 1.0), seed);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

struct GrainParams {
    float amount;
    float scale;
    uint seed;
    uint padding;
};

kernel void filmLuminanceGrainKernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant GrainParams &params [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) { return; }
    float4 c = inTex.read(gid);
    float luma = dot(c.rgb, float3(0.299, 0.587, 0.114));

    // Bell-shaped luminance response: strongest in midtones, gentle in shadows and highlights
    float midWeight = clamp(1.0 - 2.8 * pow(luma - 0.48, 2.0), 0.22, 1.0);

    float2 pos = float2(gid) / max(params.scale, 1.0);
    float fine = valueNoise(pos * 1.35, params.seed) - 0.5;
    float med = valueNoise(pos * 0.52 + float2(17.3, 9.1), params.seed ^ 0x51F15EEDu) - 0.5;
    float grain = (fine * 0.65 + med * 0.35) * params.amount * midWeight * 1.45;

    // Subtle organic monochrome-dominant grain with tiny chroma dispersion
    float chromaR = (hash12(pos, params.seed ^ 0x111u) - 0.5) * params.amount * 0.12;
    float chromaB = (hash12(pos, params.seed ^ 0x222u) - 0.5) * params.amount * 0.12;

    float3 rgb = clamp(c.rgb + float3(grain + chromaR, grain, grain + chromaB), 0.0, 1.0);
    outTex.write(float4(rgb, c.a), gid);
}

struct DevelopmentParams {
    float variation;
    float edgeIrregularity;
    uint seed;
    uint width;
    uint height;
};

kernel void filmDevelopmentVariationKernel(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant DevelopmentParams &params [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) { return; }
    float4 c = inTex.read(gid);
    float2 uv = float2(gid) / float2(max(params.width, 1u), max(params.height, 1u));

    // Multi-octave low-frequency uneven chemical development
    float n1 = valueNoise(uv * 3.8, params.seed ^ 0x5A5A1234u);
    float n2 = valueNoise(uv * 8.5 + float2(5.2, 3.7), params.seed ^ 0x99887766u);
    float dev = (n1 * 0.65 + n2 * 0.35) - 0.5;

    float lumaShift = dev * params.variation * 0.32;
    float warmShift = (n2 - 0.5) * params.variation * 0.14;
    float3 rgb = c.rgb + float3(lumaShift + warmShift, lumaShift, lumaShift - warmShift * 0.8);

    // Restrained peel-apart edge irregularity along outer 2.5% border
    if (params.edgeIrregularity > 0.001) {
        float edgeDist = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
        float edgeNoise = valueNoise(uv * 26.0, params.seed ^ 0x33445566u);
        float borderZone = smoothstep(0.030, 0.0, edgeDist + (edgeNoise - 0.5) * 0.012);
        float soften = borderZone * params.edgeIrregularity * 0.45;
        rgb = mix(rgb, float3(0.92, 0.90, 0.85), soften * 0.35);
    }

    outTex.write(float4(clamp(rgb, 0.0, 1.0), c.a), gid);
}
