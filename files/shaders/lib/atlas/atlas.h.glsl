@link "lib/atlas/atlas_fake.glsl" if !@useTextureAtlas
@link "lib/atlas/atlas.glsl" if @useTextureAtlas

vec4 adjustFromAtlas(sampler2D sampler, vec2 uv, vec4 posAndSize);
vec4 adjustFromAtlasWithCoverage(sampler2D sampler, vec2 uv, vec4 posAndSize);
