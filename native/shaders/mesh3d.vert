#version 450

layout(location = 0) in vec3 inPos;
layout(location = 1) in vec3 inNormal;
layout(location = 2) in vec4 inColor;
layout(location = 3) in vec2 inUV;
layout(location = 4) in mat4 instanceModel;

layout(push_constant) uniform PushConst {
    mat4 mvp;
    mat4 normal_mat;
} pc;

layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec3 fragNormal;
layout(location = 2) out vec2 fragUV;

void main() {
    gl_Position = pc.mvp * instanceModel * vec4(inPos, 1.0);
    fragColor   = inColor;
    fragNormal  = normalize(mat3(pc.normal_mat) * mat3(instanceModel) * inNormal);
    fragUV      = inUV;
}
