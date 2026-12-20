// Daydreamer/Scenes/BreakShaders.metal
//
// One fragment function per break scene, named after `BreakScene.id`.
// Compiled when the app runs (see MetalBreakSceneRenderer), so building needs no Metal Toolchain.
// Colors are sRGB-encoded, as is the render target. White text goes on top, so keep scenes dark.

#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 resolution; // pixels
    float time;        // seconds
};

struct VertexOut {
    float4 position [[position]];
};

/// A single triangle that covers the screen.
vertex VertexOut fullscreenVertex(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    return { float4(corner * 2.0 - 1.0, 0.0, 1.0) };
}

// MARK: - Helpers

static float hash21(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float2 hash22(float2 p) {
    float3 q = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

static float noise(float2 p) {
    float2 cell = floor(p), f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(hash21(cell), hash21(cell + float2(1, 0)), u.x),
               mix(hash21(cell + float2(0, 1)), hash21(cell + float2(1, 1)), u.x), u.y);
}

static float fbm(float2 p, int octaves) {
    const float2x2 turn = float2x2(0.8, 0.6, -0.6, 0.8); // hides the noise grid
    float sum = 0.0, amplitude = 0.5, total = 0.0;
    for (int i = 0; i < octaves; i++) {
        sum += amplitude * noise(p);
        total += amplitude;
        amplitude *= 0.5;
        p = turn * p * 2.03 + 17.1;
    }
    return sum / total;
}

/// Centered, y up, one unit per screen height.
static float2 centered(float4 position, constant Uniforms &u) {
    return (float2(position.x, u.resolution.y - position.y) - 0.5 * u.resolution) / u.resolution.y;
}

/// Adds triangular noise of at most half an 8-bit step, so dark gradients don't band.
static float4 finish(float3 color, float4 position) {
    float3 a = float3(hash21(position.xy), hash21(position.xy + 71.7), hash21(position.xy + 173.3));
    float3 b = float3(hash21(position.xy + 31.1), hash21(position.xy + 113.9), hash21(position.xy + 211.3));
    return float4(saturate(color + (a + b - 1.0) * 0.5 / 255.0), 1.0);
}

/// Stars with a Gaussian falloff, at most one per cell.
static float3 stars(float2 p, float density, float size, float time) {
    p *= density;
    float2 cell = floor(p);
    float2 random = hash22(cell);
    float presence = hash21(cell + 7.7);
    if (presence < 0.55) { return float3(0); }
    float2 offset = fract(p) - mix(float2(0.25), float2(0.75), random);
    float glow = exp(-dot(offset, offset) / (size * size * mix(0.5, 1.4, random.x)));
    float breath = 0.72 + 0.28 * sin(time * mix(0.25, 0.7, random.y) + random.x * 6.28);
    float3 tint = mix(float3(0.72, 0.82, 1.0), float3(1.0, 0.88, 0.72), random.y);
    return tint * glow * breath * (presence - 0.55) / 0.45;
}

/// Out-of-focus discs, at most one per cell. rgb is light; `cells` sets how many fit in the screen height.
static float3 bokeh(float2 p, float cells, float time, float softness, float3 colorA, float3 colorB, float seed) {
    p *= cells;
    p.y += hash21(float2(floor(p.x), seed)); // so the discs don't line up in rows
    float2 cell = floor(p);
    float2 random = hash22(cell + seed);
    float presence = hash21(cell + seed * 1.7 + 3.1);
    if (presence < 0.45) { return float3(0); }
    float radius = mix(0.14, 0.30, random.x);
    float distance = length(fract(p) - mix(float2(0.34), float2(0.66), random.yx));
    float disc = 1.0 - smoothstep(radius * (1.0 - softness), radius * (1.0 + 0.12 * softness), distance);
    disc *= 0.75 + 0.25 * smoothstep(0.0, radius, distance); // lenses brighten the rim slightly
    float breath = 0.7 + 0.3 * sin(time * mix(0.2, 0.5, random.y) + presence * 40.0);
    return mix(colorA, colorB, step(0.62, random.y)) * disc * breath * mix(0.35, 1.0, hash21(cell + seed + 9.2));
}

// MARK: - Paper Dusk

fragment float4 paperDusk(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float breath = 0.5 + 0.5 * sin(u.time * 0.7854); // 8 s, like the countdown's halo

    // Lamp light falling from the upper right.
    float2 lamp = p - float2(0.42, 0.52);
    float pool = exp(-dot(lamp, lamp) * mix(1.55, 1.25, breath));
    float spill = exp(-length(lamp) * 1.1);
    float mottling = fbm(p * 1.6 + float2(u.time * 0.012, -u.time * 0.008), 4);

    float light = pool * 0.50 + spill * 0.30 + (mottling - 0.5) * 0.16;
    light *= 0.93 + 0.07 * breath;
    float3 color = mix(float3(0.066, 0.053, 0.046), float3(0.80, 0.56, 0.34), saturate(light));

    // Cold-pressed grain: a height field lit from the lamp's side.
    float2 grain = in.position.xy * 1080.0 / max(u.resolution.y, 540.0);
    float2 toLight = float2(0.9, -0.9);
    float tooth = fbm(grain * 0.16, 3) - fbm((grain + toLight) * 0.16, 3);
    float fiber = fbm(grain * float2(0.035, 0.33), 2) - 0.5;
    color *= 1.0 + tooth * 0.50 + fiber * 0.05;

    color *= 1.0 - 0.22 * smoothstep(0.4, 1.1, length(p * float2(0.75, 1.0)));
    return finish(color, in.position);
}

// MARK: - Aurora Veil

fragment float4 auroraVeil(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float t = u.time;
    float height = p.y + 0.5;

    float3 color = mix(float3(0.012, 0.030, 0.062), float3(0.018, 0.020, 0.072), height);
    color += stars(p + t * 0.0006, 16.0, 0.035, t) * 0.55 * smoothstep(0.15, 0.7, height);

    for (int i = 0; i < 3; i++) {
        float layer = float(i);
        float2 q = float2(p.x * (0.75 + layer * 0.22) + layer * 3.7, t * 0.028 + layer * 5.1);
        float bend = fbm(q, 4) - 0.5;
        float hem = 0.16 + layer * 0.14 + bend * 0.62; // lower edge of this curtain
        float above = height - hem;

        // Rays follow the folds, so they bunch up where the curtain turns.
        float along = p.x * 4.2 + bend * 9.0 + layer * 11.0 + above * (0.9 + bend * 5.0);
        float rays = fbm(float2(along, t * 0.07 + height * 0.35), 3);
        rays = mix(0.35, 1.25, smoothstep(0.25, 0.8, rays));

        float curtain = smoothstep(-0.07, 0.10, above) * exp(-max(above, 0.0) * mix(4.2, 2.6, rays));
        float drift = 0.35 + 0.65 * smoothstep(0.28, 0.68, fbm(float2(p.x * 0.8 - t * 0.02, layer * 9.0 + t * 0.015), 3));
        float3 tint = mix(float3(0.10, 0.62, 0.50), float3(0.10, 0.42, 0.62), smoothstep(0.0, 0.28, above));
        tint = mix(tint, float3(0.26, 0.20, 0.62), smoothstep(0.18, 0.60, above));
        color += tint * curtain * rays * drift * (0.74 - layer * 0.15);
    }

    color = 1.0 - exp(-color * 1.15); // overlapping curtains shouldn't clip
    return finish(color, in.position);
}

// MARK: - Silk Sunset

fragment float4 silkSunset(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float t = u.time * 0.10;

    // Fold the plane over itself a few times; the creases read as silk.
    float2 q = p * float2(0.9, 1.5);
    for (int i = 1; i <= 4; i++) {
        float f = float(i);
        q.y += 0.26 / f * sin(f * 1.35 * q.x + t * (1.0 + 0.17 * f) + f * 1.9);
        q.x += 0.20 / f * sin(f * 1.70 * q.y - t * 0.8 + f * 2.7);
    }
    float fold = 0.5 + 0.5 * sin(q.y * 8.5 + q.x * 3.2);
    float sheen = pow(fold, 4.0) * (0.45 + 0.55 * sin(q.x * 2.1 - t) * sin(q.x * 2.1 - t));

    float level = saturate(p.y + 0.5 + (q.y - p.y * 1.5) * 0.42); // 0 bottom, 1 top
    float3 plum = float3(0.115, 0.070, 0.165), violet = float3(0.255, 0.140, 0.290);
    float3 rose = float3(0.560, 0.275, 0.265), amber = float3(0.800, 0.500, 0.270);
    float3 color = mix(plum, rose, smoothstep(0.0, 0.30, level));
    color = mix(color, amber, smoothstep(0.22, 0.42, level));
    color = mix(color, rose, smoothstep(0.42, 0.62, level));
    color = mix(color, violet, smoothstep(0.56, 0.80, level));
    color = mix(color, plum, smoothstep(0.78, 1.05, level));

    color *= 0.56 + 0.40 * fold;
    color += float3(0.95, 0.66, 0.46) * sheen * 0.15;
    color *= 1.0 - 0.25 * smoothstep(0.45, 1.15, length(p));
    return finish(color, in.position);
}

// MARK: - Forest Shafts

fragment float4 forestShafts(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float t = u.time;
    float2 sun = float2(-0.62, 0.78);

    float mist = fbm(p * float2(1.5, 2.4) + float2(t * 0.020, t * 0.006), 4);
    float glow = exp(-length((p - sun) * float2(0.85, 1.0)) * 1.45);
    float3 color = mix(float3(0.016, 0.046, 0.036), float3(0.070, 0.145, 0.095), p.y + 0.5);
    color += float3(0.60, 0.62, 0.34) * glow * 0.62;
    color += float3(0.16, 0.25, 0.17) * mist * mist * 0.42;

    // Trunks: two rows of soft verticals, the far one paler in the mist.
    for (int i = 0; i < 2; i++) {
        float row = float(i);
        float x = p.x * (2.6 + row * 2.4) + row * 4.3 + (noise(float2(p.y * 1.3, row * 7.0)) - 0.5) * 0.22;
        float cell = floor(x);
        float middle = 0.35 + 0.30 * hash21(float2(cell, row * 13.0 + 2.0));
        float width = mix(0.07, 0.17, hash21(float2(cell, row * 5.0 + 8.0)));
        float trunk = 1.0 - smoothstep(width * 0.55, width * 1.25, abs(fract(x) - middle));
        trunk *= step(0.35, hash21(float2(cell, row * 3.0 + 21.0)));
        color *= 1.0 - trunk * (0.58 - row * 0.28);
    }

    // Shafts fan out from the sun, broken up by the canopy and the mist.
    float2 ray = p - sun;
    float angle = atan2(ray.x, -ray.y);
    float shafts = noise(float2(angle * 7.0 + t * 0.018, t * 0.05)) * 0.65
                 + noise(float2(angle * 15.0 - t * 0.025, t * 0.07 + 5.0)) * 0.35;
    shafts = smoothstep(0.32, 0.95, shafts);
    shafts *= exp(-length(ray) * 0.95) * smoothstep(0.02, 0.35, length(ray)) * (0.55 + 0.75 * mist);
    color += float3(0.95, 0.80, 0.46) * shafts * 0.62;

    // Pollen drifting through the light.
    float lit = 0.25 + 0.75 * smoothstep(0.0, 0.5, glow + shafts);
    float2 sway = float2(sin(t * 0.11) * 0.03, -t * 0.006);
    color += bokeh(p + sway, 4.0, t, 0.55, float3(0.75, 0.80, 0.42), float3(0.90, 0.72, 0.40), 11.0) * 0.12 * lit;
    color += bokeh(p * 1.1 + sway * 1.8 + 4.0, 8.0, t, 0.75, float3(0.80, 0.84, 0.50), float3(0.95, 0.80, 0.48), 29.0) * 0.19 * lit;

    color = 1.0 - exp(-color * 1.2);
    return finish(color, in.position);
}

// MARK: - Starry Drift

fragment float4 starryDrift(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float t = u.time;
    float2 drift = float2(t * 0.0022, t * 0.0007);

    float3 color = mix(float3(0.014, 0.018, 0.046), float3(0.034, 0.028, 0.078), p.y + 0.5);

    // A faint river of cloud across the sky.
    float2 band = float2(p.x * 0.82 + p.y * 0.57, -p.x * 0.57 + p.y * 0.82);
    float2 warp = float2(fbm(band * 1.4 + t * 0.006, 3), fbm(band * 1.4 + 9.0 - t * 0.005, 3)) - 0.5;
    float cloud = fbm(band * float2(1.3, 2.6) + warp * 1.6 + drift * 2.0, 5);
    float river = exp(-pow(abs(band.y + warp.x * 0.35) * 2.6, 2.0));
    color += mix(float3(0.14, 0.12, 0.34), float3(0.34, 0.19, 0.28), warp.y + 0.5) * river * smoothstep(0.28, 0.85, cloud) * 0.62;

    // Near stars are larger and drift faster.
    color += stars(p + drift, 34.0, 0.060, t) * (0.40 + 0.45 * river);
    color += stars(p + drift * 2.2 + 3.0, 17.0, 0.050, t) * 0.75;
    color += stars(p + drift * 4.0 + 8.0, 7.0, 0.034, t) * 0.95;
    color += stars(p + drift * 4.0 + 8.0, 7.0, 0.130, t) * 0.10; // their halos

    return finish(color, in.position);
}

// MARK: - Rainy Glass

/// Soft slanted streaks, at most one per cell.
static float rain(float2 p, float columns, float speed, float time, float seed) {
    p.x += p.y * 0.10; // wind
    p.x *= columns;
    float column = floor(p.x);
    float random = hash21(float2(column, seed));
    float y = p.y * 1.5 + time * speed * mix(0.8, 1.25, random) + random * 17.0;
    float drop = hash21(float2(column, floor(y) + seed * 3.0));
    if (drop < 0.5) { return 0.0; }
    float across = (fract(p.x) - mix(0.3, 0.7, drop)) / 0.11;
    float along = fract(y);
    return exp(-across * across) * smoothstep(0.0, 0.10, along) * smoothstep(0.42, 0.10, along) * (drop - 0.3);
}

fragment float4 rainyGlass(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
    float2 p = centered(in.position, u);
    float t = u.time;

    float mist = fbm(p * 1.7 + float2(t * 0.014, -t * 0.010), 4);
    float street = exp(-pow((p.y + 0.30) * 2.5, 2.0)); // city lights gather low
    float3 color = mix(float3(0.030, 0.040, 0.068), float3(0.044, 0.058, 0.104), p.y + 0.5);
    color += float3(0.36, 0.22, 0.12) * street * (0.20 + 0.28 * mist);
    color += float3(0.10, 0.13, 0.20) * mist * 0.30;

    float3 amber = float3(1.00, 0.58, 0.22), blue = float3(0.26, 0.48, 0.95);
    float2 refraction = (float2(noise(p * 7.0 + t * 0.05), noise(p * 7.0 + 40.0 - t * 0.05)) - 0.5) * 0.012;
    float2 q = p + refraction;
    float lights = 0.10 + 0.90 * exp(-pow((p.y + 0.24) * 2.7, 2.0));
    color += bokeh(q + float2(0.3, 0.13), 3.2, t, 0.35, amber, blue, 3.0) * 0.30 * lights;
    color += bokeh(q + float2(1.7, 0.41), 5.0, t, 0.28, amber, blue, 17.0) * 0.42 * lights;
    color += bokeh(q + float2(4.1, 0.77), 8.5, t, 0.40, float3(1.0, 0.70, 0.36), blue, 41.0) * 0.46 * lights;

    float streaks = rain(p, 46.0, 1.5, t, 1.0) * 0.55 + rain(p + 2.3, 26.0, 2.1, t, 5.0) * 0.8;
    color += float3(0.62, 0.72, 0.88) * streaks * (0.10 + 0.10 * street);

    color = 1.0 - exp(-color * 1.15);
    color *= 1.0 - 0.22 * smoothstep(0.45, 1.15, length(p));
    return finish(color, in.position);
}
