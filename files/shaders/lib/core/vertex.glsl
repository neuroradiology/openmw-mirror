#version 120

#if @skinned

#extension GL_ARB_uniform_buffer_object : require

attribute vec4 aBoneIndex;
attribute vec3 aBoneWeight;
layout(std140) uniform BonePaletteBinding
{
    mat4 bonePalette[@bonePaletteSize];
};
#endif

#include "lib/core/vertex.h.glsl"

uniform mat4 projectionMatrix;

#if @skinned
mat4 getSkinMatrix() {
    mat4 skinMatrix = mat4(0.0);

    float w4 = 1.0 - (aBoneWeight.x + aBoneWeight.y + aBoneWeight.z);
    vec4 weights = vec4(aBoneWeight, w4);

    for (int i = 0; i < 4; ++i)
    {
        int boneIndex = int(aBoneIndex[i]);
        float boneWeight = weights[i];
        if (boneWeight <= 0.0)
            continue;
        skinMatrix += boneWeight * bonePalette[boneIndex];
    }

    return skinMatrix;
}
#endif

void doSkinning(in vec4 inPosition, in vec3 inNormal, out vec4 position, out vec3 normal)
{
#if @skinned
    position = vec4(0.0);
    normal = vec3(0.0);

    mat4 skinMatrix = getSkinMatrix();

    position = skinMatrix * inPosition;
    normal = normalize((skinMatrix * vec4(inNormal, 0.0)).xyz);
#else
    position = inPosition;
    normal = inNormal;
#endif
}

void doSkinning(
    in vec4 inPosition, in vec3 inNormal, in vec4 inTangent, out vec4 position, out vec3 normal, out vec4 tangent)
{
#if @skinned
    position = vec4(0.0);
    normal = vec3(0.0);
    tangent = vec4(0.0);

    mat4 skinMatrix = getSkinMatrix();

    tangent = skinMatrix * inTangent;
    position = skinMatrix * inPosition;
    normal = normalize((skinMatrix * vec4(inNormal, 0.0)).xyz);
#else
    position = inPosition;
    normal = inNormal;
    tangent = inTangent;
#endif
}

vec4 modelToClip(vec4 pos)
{
    return projectionMatrix * modelToView(pos);
}

vec4 modelToView(vec4 pos)
{
    return gl_ModelViewMatrix * pos;
}

vec4 viewToClip(vec4 pos)
{
    return projectionMatrix * pos;
}
