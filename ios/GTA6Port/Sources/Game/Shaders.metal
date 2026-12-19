#include <metal_stdlib>
using namespace metal;

// Layout identique à `SceneVertex` côté Swift (32 octets, aligné 16).
struct SceneVertex {
    float3 position;
    float4 color;
};

struct RasterizerData {
    float4 position [[position]];
    float4 color;
};

vertex RasterizerData scene_vertex(uint vid [[vertex_id]],
                                   constant SceneVertex *vertices [[buffer(0)]]) {
    RasterizerData out;
    SceneVertex v = vertices[vid];
    // Les sommets arrivent déjà projetés en espace NDC par le renderer CPU.
    out.position = float4(v.position.xy, 0.0, 1.0);
    out.color = v.color;
    return out;
}

fragment float4 scene_fragment(RasterizerData in [[stage_in]]) {
    return in.color;
}
