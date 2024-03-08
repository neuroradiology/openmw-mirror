@link "lib/material/alpha.glsl"

#define FUNC_NEVER                          512 // 0x0200
#define FUNC_LESS                           513 // 0x0201
#define FUNC_EQUAL                          514 // 0x0202
#define FUNC_LEQUAL                         515 // 0x0203
#define FUNC_GREATER                        516 // 0x0204
#define FUNC_NOTEQUAL                       517 // 0x0205
#define FUNC_GEQUAL                         518 // 0x0206
#define FUNC_ALWAYS                         519 // 0x0207

float mipmapLevel(vec2 scaleduv);
float coveragePreservingAlphaScale(vec2 textureSize, vec2 uv);
vec2 getTextureSize(sampler2D sampler);
float coveragePreservingAlphaScale(sampler2D diffuseMap, vec2 uv);
float alphaTest(float alpha, float ref);
