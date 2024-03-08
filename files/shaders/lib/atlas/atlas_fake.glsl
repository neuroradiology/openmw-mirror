#version 120

#include "lib/atlas/atlas.h.glsl"
#include "lib/material/alpha.h.glsl"

vec4 adjustFromAtlasImpl(sampler2D sampler, vec2 uv, vec4 posAndSize, inout vec2 absolutePos)
{
    absolutePos = getTextureSize(sampler);
    return texture2D(sampler, uv);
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
