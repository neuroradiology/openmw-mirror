#version 130

#extension GL_EXT_gpu_shader4 : require

#include "lib/atlas/atlas.h.glsl"
#include "lib/material/alpha.h.glsl"

uniform bool textureAtlas = false;


vec4 adjustFromAtlasImpl(sampler2D sampler, vec2 uv, vec4 posAndSize, inout vec2 absolutePos)
{
    vec4 result;
    if (textureAtlas)
    {
        absolutePos = uv * textureSize(sampler, 0) * posAndSize.zw;
        float lod = mipmapLevel(absolutePos);

        uv = posAndSize.xy + posAndSize.zw * fract(uv);
        result = textureLod(sampler, uv, lod);
    }
    else
    {
        absolutePos = getTextureSize(sampler);
        result = texture2D(sampler, uv);
    }
    return result;
}

vec4 adjustFromAtlas(sampler2D sampler, vec2 uv, vec4 posAndSize)
{
    vec2 absolutePos;
    return adjustFromAtlasImpl(sampler, uv, posAndSize, absolutePos);
}

vec4 adjustFromAtlasWithCoverage(sampler2D sampler, vec2 uv, vec4 posAndSize)
{
    vec2 absolutePos;
    vec4 result = adjustFromAtlasImpl(sampler, uv, posAndSize, absolutePos);
    result.a *= coveragePreservingAlphaScale(absolutePos, uv);
    return result;
}
