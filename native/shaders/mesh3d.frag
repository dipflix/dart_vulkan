#version 450

layout(location = 0) in vec4 fragColor;
layout(location = 1) in vec3 fragNormal;
layout(location = 2) in vec2 fragUV;

layout(set = 0, binding = 0) uniform sampler2D texAtlas;

layout(location = 0) out vec4 outColor;

void main() {
    // alpha > 1.5 = emissive/unlit mode (gizmos, outlines)
    if (fragColor.a > 1.5) {
        outColor = vec4(fragColor.rgb, 1.0);
        return;
    }
    vec4 tex = texture(texAtlas, fragUV);
    // Vertex color already carries face shading + AO; just tint by texture
    outColor = vec4(fragColor.rgb * tex.rgb, fragColor.a * tex.a);
}
