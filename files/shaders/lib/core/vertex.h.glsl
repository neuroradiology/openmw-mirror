@link "lib/core/vertex.glsl" if !@useOVR_multiview
@link "lib/core/vertex_multiview.glsl" if @useOVR_multiview

void doSkinning(in vec4 inPosition, in vec3 inNormal, out vec4 position, out vec3 normal);
void doSkinning(in vec4 inPosition, in vec3 inNormal, in vec4 inTangent, out vec4 position, out vec3 normal, out vec4 tangent);

vec4 modelToClip(vec4 pos);
vec4 modelToView(vec4 pos);
vec4 viewToClip(vec4 pos);
