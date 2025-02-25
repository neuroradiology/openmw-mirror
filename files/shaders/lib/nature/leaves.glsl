#version 120

#include "lib/nature/leaves.h.glsl"

uniform float osg_SimulationTime;
uniform float windSpeed;

vec2 smoothstep_noclamp(vec2 x)
{
    return x * x * (3.0 - 2.0 * x);
}

vec4 transformLeafVertex(LeafParams params, vec4 position, vec4 color, vec3 normal)
{
    const vec2 axisFrequencyFactor = vec2(0.1, 0.25);

    float wind = windSpeed * osg_SimulationTime * 100.0;
    float spatialOffset = dot(position.xyz, vec3(1.0));

    vec2 phase = fract(axisFrequencyFactor * (wind * params.mLeafFrequency) + spatialOffset + 0.5);
    vec2 leafMotion = smoothstep_noclamp(abs(2.0 * phase - 1.0));
    float normalMultiplier = (leafMotion.x + 0.1 * leafMotion.y) * (color.a * params.mLeafAmplitude);
    position.xyz += normal.xyz * normalMultiplier;

    return position;
}
