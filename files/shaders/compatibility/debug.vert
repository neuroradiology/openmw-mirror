#version 120

#include "lib/core/vertex.h.glsl"

uniform vec3 color;
uniform vec3 trans;
uniform vec4 rotation;  // Quaternion (x, y, z, w)
uniform vec3 scale;
uniform bool useNormalAsColor;
uniform bool useAdvancedShader = false;
uniform int shapeType = 0;  // 0=cube/sphere, 1=cylinder (for tapered scaling)

centroid varying vec4 passColor;
varying vec3 vertexNormal;

// Apply quaternion rotation to a vector
vec3 rotateByQuat(vec3 v, vec4 q)
{
    // q = (x, y, z, w) where w is the scalar part
    vec3 qvec = q.xyz;
    float qw = q.w;
    
    // v' = v + 2 * cross(qvec, cross(qvec, v) + qw * v)
    vec3 t = 2.0 * cross(qvec, cross(qvec, v) + qw * v);
    return v + t;
}

void main()
{
    if(!useAdvancedShader)
    {
        gl_Position = modelToClip( vec4(gl_Vertex));
        vertexNormal = vec3(1., 1., 1.);
        passColor  = gl_Color;
    }
    else
    {
        // Apply transformations: scale -> rotate -> translate
        vec3 scaledVertex;
        
        // Check if this is a tapered cylinder (radiusTop != radiusBottom)
        // shapeType: 0=cube/sphere, 1=cylinder
        // For cylinders: scale.x = radiusTop, scale.y = radiusBottom, scale.z = height
        if (shapeType == 1 && abs(scale.x - scale.y) > 0.001)
        {
            // Tapered cylinder/cone: interpolate XY scale based on Z position
            float t = (gl_Vertex.z + 0.5);  // 0 at bottom (-0.5), 1 at top (0.5)
            float radiusScale = mix(scale.y, scale.x, t);  // Lerp from bottom to top radius
            
            scaledVertex = gl_Vertex.xyz;
            scaledVertex.xy *= radiusScale;  // Scale XY by interpolated radius
            scaledVertex.z *= scale.z;       // Scale Z by height
        }
        else
        {
            // Uniform scaling for cubes, spheres, and regular cylinders
            scaledVertex = gl_Vertex.xyz * scale;
        }
        
        vec3 rotatedVertex = rotateByQuat(scaledVertex, rotation);
        gl_Position = modelToClip( vec4(rotatedVertex + trans, 1));

        vec3 transformedNormal = useNormalAsColor ? vec3(1., 1., 1.) : rotateByQuat(gl_Normal.xyz, rotation);
        vertexNormal = transformedNormal;
        vec3 colorOut = useNormalAsColor? gl_Normal.xyz : color;
        passColor = vec4(colorOut, 1.);
    }
}
