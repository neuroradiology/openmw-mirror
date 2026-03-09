#ifndef LIB_MATERIAL_PARALLAX
#define LIB_MATERIAL_PARALLAX

#define PARALLAX_SCALE 0.04
#define PARALLAX_BIAS -0.02
#define PARALLAX_STEPS 4

// Iterative Parallax Mapping with Slope Information by Mátyás Premecz:
// https://old.cescg.org/CESCG-2006/papers/TUBudapest-Premecz-Matyas.pdf
vec2 getIterativeParallaxOffset(sampler2D normalMap, vec2 uv, vec3 eyeDir)
{
    vec3 ray = vec3(0.0);

    for (int i = 0; i < PARALLAX_STEPS; i++)
    {
        vec4 texSample = texture2D(normalMap, uv + ray.xy);
        float sampledHeight = texSample.a * PARALLAX_SCALE + PARALLAX_BIAS;
        float heightDiff = sampledHeight - ray.z;
        // Scale step by the normal's Z to attenuate on steep slopes.
        ray += eyeDir * heightDiff * texSample.z;
    }

    return ray.xy;
}

// Oblivion-style meshes store height in the diffuse map alpha (NIF applyMode 4).
vec2 getDiffuseParallaxOffset(sampler2D diffuseMap, vec2 uv, vec3 eyeDir)
{
    float height = texture2D(diffuseMap, uv).a;
    return eyeDir.xy * (height * PARALLAX_SCALE + PARALLAX_BIAS);
}

#endif
