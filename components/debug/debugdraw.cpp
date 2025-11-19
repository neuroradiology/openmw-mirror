#include "debugdraw.hpp"
#include <components/sceneutil/nodecallback.hpp>
#include <components/shader/shadermanager.hpp>
#include <components/debug/debuglog.hpp>

#include <osg/Array>
#include <osg/Drawable>
#include <osg/GLExtensions>
#include <osg/Geometry>
#include <osg/LineWidth>
#include <osg/Program>
#include <osg/Uniform>
#include <osg/Vec3>

#include <mutex>

static osg::Vec3 sphereCoordToCartesian(float theta, float phi, float r)
{
    osg::Vec3 returnVec = osg::Vec3(0.0, 0.0, 0.0);
    float phiToHorizontal = osg::PI_2f - phi;
    returnVec.x() = std::cos(theta);
    returnVec.y() = std::sin(theta);
    returnVec.z() = std::sin(phiToHorizontal);

    returnVec.x() *= std::cos(phiToHorizontal);
    returnVec.y() *= std::cos(phiToHorizontal);
    returnVec.x() *= r;
    returnVec.z() *= r;

    returnVec.y() *= r;
    return returnVec;
}

void Debug::DebugDrawer::beginFrameSubmission()
{
    std::lock_guard<std::mutex> lock(mPendingMutex);
    mPendingDraws.clear();
    mPendingReady = false;
    mPendingActive = false;
    mManualSubmission = true;
}

void Debug::DebugDrawer::endFrameSubmission()
{
    {
        std::lock_guard<std::mutex> lock(mPendingMutex);
        if (!mManualSubmission)
            return;
        mPendingReady = true;
        mManualSubmission = false;
    }

    presentPendingDraws();
}

static void generateWireCube(osg::Geometry& geom, float dim)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;

    osg::Vec2i indexPos[] = { osg::Vec2i(0, 0), osg::Vec2i(1, 0), osg::Vec2i(1, 1), osg::Vec2i(0, 1) };

    for (int i = 0; i < 4; i++)
    {
        osg::Vec3 vert1 = osg::Vec3(indexPos[i].x() - 0.5f, indexPos[i].y() - 0.5f, 0.5f);
        int next = (i + 1) % 4;
        osg::Vec3 vert2 = osg::Vec3(indexPos[next].x() - 0.5f, indexPos[next].y() - 0.5f, 0.5f);

        vertices->push_back(vert1 * dim);
        vertices->push_back(vert2 * dim);
        vert1.z() *= -1;
        vert2.z() *= -1;
        vertices->push_back(vert1 * dim);
        vertices->push_back(vert2 * dim);

        auto vert3 = vert1;
        vert3.z() *= -1;
        vertices->push_back(vert1 * dim);
        vertices->push_back(vert3 * dim);
    }
    for (std::size_t i = 0; i < vertices->size(); i++)
    {
        normals->push_back(osg::Vec3(1., 1., 1.));
    }

    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    geom.addPrimitiveSet(new osg::DrawArrays(osg::PrimitiveSet::LINES, 0, static_cast<GLsizei>(vertices->size())));
}

static void generateCube(osg::Geometry& geom, float dim)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
    osg::ref_ptr<osg::DrawElementsUShort> indices = new osg::DrawElementsUShort(osg::DrawElementsUShort::TRIANGLES, 0);

    for (GLushort iFace = 0; iFace < 6; iFace++)
    {
        osg::Vec3f normale(0., 0., 0.);
        osg::Vec3f u(0., 0., 0.);
        osg::Vec3f v(0., 0., 0.);
        GLushort axis = iFace / 2;
        float floatDir = iFace % 2 == 0 ? -1.f : 1.f;
        normale[axis] = floatDir;
        u[(axis + 1) % 3] = 1.0;
        v[(axis + 2) % 3] = 1.0;

        for (int iPoint = 0; iPoint < 4; iPoint++)
        {
            float iu = iPoint % 2 == 1
                ? floatDir
                : -floatDir; // This is to get the right triangle orientation when the normal changes*
            float iv = iPoint / 2 == 1 ? 1.f : -1.f;
            osg::Vec3f point = (u * iu) + (v * iv);
            point = (point + normale);
            point = point * (dim * 0.5f);
            vertices->push_back(point);
            normals->push_back(normale);
        }
        GLushort startVertex(iFace * 4);
        GLushort newFace1[]
            = { startVertex, static_cast<GLushort>(startVertex + 1u), static_cast<GLushort>(startVertex + 2u) };
        for (int i = 0; i < 3; i++)
        {
            indices->push_back(newFace1[i]);
        }
        GLushort newFace2[] = { static_cast<GLushort>(startVertex + 2u), static_cast<GLushort>(startVertex + 1u),
            static_cast<GLushort>(startVertex + 3u) };
        for (int i = 0; i < 3; i++)
        {
            indices->push_back(newFace2[i]);
        }
    }
    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    geom.addPrimitiveSet(indices);
}

static void generateSphere(osg::Geometry& geom, float radius, int rings, int sectors)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
    osg::ref_ptr<osg::DrawElementsUShort> indices = new osg::DrawElementsUShort(osg::DrawElementsUShort::TRIANGLES, 0);

    float const R = 1.0f / (float)(rings - 1);
    float const S = 1.0f / (float)(sectors - 1);

    for (int r = 0; r < rings; r++)
    {
        for (int s = 0; s < sectors; s++)
        {
            float const y = std::sin(-osg::PI_2 + osg::PI * r * R);
            float const x = std::cos(2 * osg::PI * s * S) * std::sin(osg::PI * r * R);
            float const z = std::sin(2 * osg::PI * s * S) * std::sin(osg::PI * r * R);

            osg::Vec3f pos(x * radius, y * radius, z * radius);
            osg::Vec3f normal(x, y, z);
            normal.normalize();

            vertices->push_back(pos);
            normals->push_back(normal);
        }
    }

    for (int r = 0; r < rings - 1; r++)
    {
        for (int s = 0; s < sectors - 1; s++)
        {
            int curRow = r * sectors;
            int nextRow = (r + 1) * sectors;

            indices->push_back(curRow + s);
            indices->push_back(nextRow + s);
            indices->push_back(nextRow + (s + 1));

            indices->push_back(curRow + s);
            indices->push_back(nextRow + (s + 1));
            indices->push_back(curRow + (s + 1));
        }
    }

    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    geom.addPrimitiveSet(indices);
}

static void generateCylinder(osg::Geometry& geom, float radiusTop, float radiusBottom, float height, int subdiv)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
    osg::ref_ptr<osg::DrawElementsUShort> indices = new osg::DrawElementsUShort(osg::DrawElementsUShort::TRIANGLES, 0);
    int vertexCount = subdiv * 4 + 2; // 2 discs + top and bottom + 2 center
    indices->reserve(vertexCount);
    int iVertex = 0;

    int beginTop = iVertex;
    auto topNormal = osg::Vec3(0., 0., 1.);
    // top disk (only if radiusTop > 0)
    if (radiusTop > 0.0f)
    {
        for (int i = 0; i < subdiv; i++)
        {
            float theta = (float(i) / float(subdiv)) * osg::PI * 2.;
            osg::Vec3 pos = sphereCoordToCartesian(theta, osg::PI_2f, 1.);
            pos *= radiusTop;
            pos.z() = height / 2.;
            vertices->push_back(pos);
            normals->push_back(topNormal);
            iVertex += 1;
        }
    }
    auto centerTop = iVertex;
    // centerTop (always add for cone tip or cylinder center)
    {
        vertices->push_back(osg::Vec3(0.f, 0.f, height / 2));
        normals->push_back(topNormal);
        iVertex += 1;
    }
    auto centerBot = iVertex;
    // centerBot (only if radiusBottom > 0)
    if (radiusBottom > 0.0f)
    {
        vertices->push_back(osg::Vec3(0.f, 0.f, -height / 2));
        normals->push_back(-topNormal);
        iVertex += 1;
    }
    // bottom disk (only if radiusBottom > 0)
    auto beginBot = iVertex;
    if (radiusBottom > 0.0f)
    {
        for (int i = 0; i < subdiv; i++)
        {
            float theta = float(i) / float(subdiv) * osg::PI * 2.;
            osg::Vec3 pos = sphereCoordToCartesian(theta, osg::PI_2f, 1.);
            pos *= radiusBottom;
            pos.z() = -height / 2.;
            vertices->push_back(pos);
            normals->push_back(-topNormal);
            iVertex += 1;
        }
    }
    // sides
    int beginSide = iVertex;
    for (int i = 0; i < subdiv; i++)
    {
        float theta = float(i) / float(subdiv) * osg::PI * 2.;
        osg::Vec3 baseDir = sphereCoordToCartesian(theta, osg::PI_2f, 1.);
        
        // Calculate normal for tapered surface
        // Normal points outward perpendicular to the slanted surface
        osg::Vec3 normal = baseDir;
        if (std::abs(radiusTop - radiusBottom) > 0.001f)
        {
            // For cones/tapered cylinders, calculate the slant angle
            float radiusDiff = radiusBottom - radiusTop;
            float slantHeight = std::sqrt(radiusDiff * radiusDiff + height * height);
            normal = baseDir * (height / slantHeight);
            normal.z() = radiusDiff / slantHeight;
        }
        
        auto posTop = baseDir * radiusTop;
        auto posBot = baseDir * radiusBottom;
        posTop.z() = height / 2.;
        posBot.z() = -height / 2.;
        vertices->push_back(posTop);
        normals->push_back(normal);
        iVertex += 1;
        vertices->push_back(posBot);
        normals->push_back(normal);
        iVertex += 1;
    }

    // create triangles sides
    for (int i = 0; i < subdiv; i++)
    {
        auto nextVert = (i + 1) % subdiv;
        auto v1 = static_cast<GLushort>(beginSide + 2 * i);
        auto v2 = static_cast<GLushort>(beginSide + 2 * i + 1);
        auto v3 = static_cast<GLushort>(beginSide + 2 * nextVert);
        auto v4 = static_cast<GLushort>(beginSide + 2 * nextVert + 1);
        indices->push_back(v1);
        indices->push_back(v2);
        indices->push_back(v4);

        indices->push_back(v4);
        indices->push_back(v3);
        indices->push_back(v1);
    }
    
    // create triangles for top disk (only if radiusTop > 0)
    if (radiusTop > 0.0f)
    {
        for (int i = 0; i < subdiv; i++)
        {
            auto nextVert = (i + 1) % subdiv;
            auto top1 = (beginTop + i);
            auto top2 = (beginTop + nextVert);

            indices->push_back(top2);
            indices->push_back(centerTop);
            indices->push_back(top1);
        }
    }
    
    // create triangles for bottom disk (only if radiusBottom > 0)
    if (radiusBottom > 0.0f)
    {
        for (int i = 0; i < subdiv; i++)
        {
            auto nextVert = (i + 1) % subdiv;
            auto bot1 = (beginBot + i);
            auto bot2 = (beginBot + nextVert);

            indices->push_back(bot1);
            indices->push_back(centerBot);
            indices->push_back(bot2);
        }
    }

    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    geom.addPrimitiveSet(indices);
}

static void generateWireSphere(osg::Geometry& geom, float radius, int latSegments, int lonSegments)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
    
    // Generate latitude lines
    for (int lat = 0; lat <= latSegments; lat++)
    {
        float theta = (float(lat) / float(latSegments)) * osg::PI;
        for (int lon = 0; lon <= lonSegments; lon++)
        {
            float phi = (float(lon) / float(lonSegments)) * osg::PI * 2.0f;
            osg::Vec3 pos = sphereCoordToCartesian(phi, theta, radius);
            vertices->push_back(pos);
            normals->push_back(pos.length() > 0 ? pos / pos.length() : osg::Vec3(0, 0, 1));
        }
    }
    
    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    
    // Create line strips for latitude circles
    for (int lat = 0; lat <= latSegments; lat++)
    {
        osg::ref_ptr<osg::DrawArrays> latLine = new osg::DrawArrays(osg::PrimitiveSet::LINE_STRIP, 
                                                                     lat * (lonSegments + 1), lonSegments + 1);
        geom.addPrimitiveSet(latLine);
    }
    
    // Create line strips for longitude circles
    for (int lon = 0; lon <= lonSegments; lon++)
    {
        osg::ref_ptr<osg::DrawElementsUInt> lonLine = new osg::DrawElementsUInt(osg::PrimitiveSet::LINE_STRIP);
        for (int lat = 0; lat <= latSegments; lat++)
        {
            lonLine->push_back(lat * (lonSegments + 1) + lon);
        }
        geom.addPrimitiveSet(lonLine);
    }
}

static void generateWireCylinder(osg::Geometry& geom, float radiusTop, float radiusBottom, float height, int subdiv)
{
    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
    
    // Top circle
    for (int i = 0; i <= subdiv; i++)
    {
        float theta = (float(i) / float(subdiv)) * osg::PI * 2.0f;
        osg::Vec3 pos = sphereCoordToCartesian(theta, osg::PI_2f, 1.);
        osg::Vec3 radialNormal = pos;  // Normal points outward radially
        pos *= radiusTop;
        pos.z() = height / 2.;
        vertices->push_back(pos);
        normals->push_back(radialNormal);
    }
    
    // Bottom circle
    for (int i = 0; i <= subdiv; i++)
    {
        float theta = (float(i) / float(subdiv)) * osg::PI * 2.0f;
        osg::Vec3 pos = sphereCoordToCartesian(theta, osg::PI_2f, 1.);
        osg::Vec3 radialNormal = pos;  // Normal points outward radially
        pos *= radiusBottom;
        pos.z() = -height / 2.;
        vertices->push_back(pos);
        normals->push_back(radialNormal);
    }
    
    geom.setVertexArray(vertices);
    geom.setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
    
    // Top circle line loop
    if (radiusTop > 0.0f)
    {
        osg::ref_ptr<osg::DrawArrays> topCircle = new osg::DrawArrays(osg::PrimitiveSet::LINE_STRIP, 0, subdiv + 1);
        geom.addPrimitiveSet(topCircle);
    }
    
    // Bottom circle line loop
    if (radiusBottom > 0.0f)
    {
        osg::ref_ptr<osg::DrawArrays> bottomCircle = new osg::DrawArrays(osg::PrimitiveSet::LINE_STRIP, subdiv + 1, subdiv + 1);
        geom.addPrimitiveSet(bottomCircle);
    }
    
    // Vertical lines connecting top and bottom (draw all of them)
    for (int i = 0; i <= subdiv; i++)
    {
        osg::ref_ptr<osg::DrawElementsUInt> vertLine = new osg::DrawElementsUInt(osg::PrimitiveSet::LINES);
        vertLine->push_back(i);
        vertLine->push_back(subdiv + 1 + i);
        geom.addPrimitiveSet(vertLine);
    }
}

static int getIndexBufferReadFromFrame(const unsigned int& nFrame)
{
    return nFrame % 2;
}

static int getIndexBufferWriteFromFrame(const unsigned int& nFrame)
{
    return (nFrame + 1) % 2;
}

namespace Debug
{
    static void makeLineInstance(osg::Geometry& lines)
    {
        auto vertices = new osg::Vec3Array;
        auto color = new osg::Vec3Array;
        lines.setDataVariance(osg::Object::STATIC);
        lines.setUseVertexBufferObjects(true);
        lines.setUseDisplayList(false);
        lines.setCullingActive(false);

        lines.setVertexArray(vertices);
        lines.setNormalArray(color, osg::Array::BIND_PER_VERTEX);

        lines.addPrimitiveSet(new osg::DrawArrays(osg::PrimitiveSet::LINES, 0, static_cast<GLsizei>(vertices->size())));
    }

    DebugCustomDraw::DebugCustomDraw()
    {
        mLinesToDraw = new osg::Geometry();
        makeLineInstance(*mLinesToDraw);
    }

    DebugCustomDraw::DebugCustomDraw(const DebugCustomDraw& copy, const osg::CopyOp& copyop)
        : Drawable(copy, copyop)
        , mShapesToDraw(copy.mShapesToDraw)
        , mLinesToDraw(copy.mLinesToDraw)
        , mCubeGeometry(copy.mCubeGeometry)
        , mCylinderGeometry(copy.mCylinderGeometry)
        , mWireCubeGeometry(copy.mWireCubeGeometry)
        , mSphereGeometry(copy.mSphereGeometry)
        , mWireSphereGeometry(copy.mWireSphereGeometry)
        , mWireCylinderGeometry(copy.mWireCylinderGeometry)
    {
    }

    void DebugCustomDraw::drawImplementation(osg::RenderInfo& renderInfo) const
    {
        auto state = renderInfo.getState();
        osg::GLExtensions* ext = osg::GLExtensions::Get(state->getContextID(), true);

        const osg::StateSet* stateSet = getStateSet();

        const osg::Program::PerContextProgram& pcp = *state->getLastAppliedProgramObject();
        auto transLocation = pcp.getUniformLocation(stateSet->getUniform("trans")->getNameID());
        auto rotLocation = pcp.getUniformLocation(stateSet->getUniform("rotation")->getNameID());
        auto colLocation = pcp.getUniformLocation(stateSet->getUniform("color")->getNameID());
        auto scaleLocation = pcp.getUniformLocation(stateSet->getUniform("scale")->getNameID());
        auto normalAsColorLocation = pcp.getUniformLocation(stateSet->getUniform("useNormalAsColor")->getNameID());
        auto shapeTypeLocation = pcp.getUniformLocation(stateSet->getUniform("shapeType")->getNameID());

        auto drawPrimitive = [&](const osg::Drawable* primitive, const osg::Vec3f& pos, const osg::Quat& rot,
                                 const osg::Vec3f& color, const osg::Vec3f& scale, const bool normalAsColor, const int shapeType = 0) {
            ext->glUniform3f(transLocation, pos.x(), pos.y(), pos.z());
            ext->glUniform4f(rotLocation, rot.x(), rot.y(), rot.z(), rot.w());
            ext->glUniform3f(colLocation, color.x(), color.y(), color.z());
            ext->glUniform3f(scaleLocation, scale.x(), scale.y(), scale.z());
            ext->glUniform1i(normalAsColorLocation, normalAsColor);
            ext->glUniform1i(shapeTypeLocation, shapeType);
            primitive->drawImplementation(renderInfo);
        };

        // Draw lines with per-instance thickness
        auto lineVertices = static_cast<osg::Vec3Array*>(mLinesToDraw->getVertexArray());
        auto lineColors = static_cast<osg::Vec3Array*>(mLinesToDraw->getNormalArray());
        size_t numLines = lineVertices->size() / 2;  // Each line has 2 vertices
        
        if (numLines > 0)
        {
            // Set shader uniforms for lines (identity transform, use color from vertex array)
            ext->glUniform3f(transLocation, 0.f, 0.f, 0.f);
            ext->glUniform4f(rotLocation, 0.f, 0.f, 0.f, 1.f);
            ext->glUniform3f(scaleLocation, 1.f, 1.f, 1.f);
            ext->glUniform1i(normalAsColorLocation, true);
            ext->glUniform1i(shapeTypeLocation, 0);
            
            // Set up vertex attribute arrays
            state->setVertexPointer(lineVertices);
            state->setNormalPointer(lineColors);
            
            // Draw each line with its own thickness
            for (size_t i = 0; i < numLines; i++)
            {
                float thickness = (i < mLineThicknesses.size()) ? mLineThicknesses[i] : 2.0f;
                glLineWidth(thickness);
                
                // Draw this line segment (2 vertices starting at index i*2)
                glDrawArrays(GL_LINES, i * 2, 2);
            }
            
            // Clean up state
            state->disableVertexPointer();
            state->disableNormalPointer();
        }

        // Draw shapes (don't clear them here - they persist until explicitly cleared)
        for (const auto& shapeToDraw : mShapesToDraw)
        {
            const osg::Geometry* geometry = nullptr;
            int shapeType = 0;  // 0=cube/sphere, 1=cylinder
            
            switch (shapeToDraw.mDrawShape)
            {
                case DrawShape::Cube:
                    geometry = mCubeGeometry;
                    shapeType = 0;
                    break;
                case DrawShape::Cylinder:
                    geometry = mCylinderGeometry;
                    shapeType = 1;  // Enable tapered scaling for cylinders
                    break;
                case DrawShape::Sphere:
                    geometry = mSphereGeometry;
                    shapeType = 0;
                    break;
                case DrawShape::WireCube:
                    geometry = mWireCubeGeometry;
                    shapeType = 0;
                    break;
                case DrawShape::WireCylinder:
                    geometry = mWireCylinderGeometry;
                    shapeType = 1;  // Enable tapered scaling for wire cylinders
                    break;
                case DrawShape::WireSphere:
                    geometry = mWireSphereGeometry;
                    shapeType = 0;
                    break;
            }
            
            // Set line thickness for this shape
            glLineWidth(shapeToDraw.mLineThickness);
            
            drawPrimitive(geometry, shapeToDraw.mPosition, shapeToDraw.mRotation, shapeToDraw.mColor, shapeToDraw.mDims, false, shapeType);
        }
        
        // Clear lines (these are redrawn every frame)
        static_cast<osg::Vec3Array*>(mLinesToDraw->getVertexArray())->clear();
        static_cast<osg::Vec3Array*>(mLinesToDraw->getNormalArray())->clear();
        static_cast<osg::DrawArrays*>(mLinesToDraw->getPrimitiveSet(0))->setCount(0);
        mLineThicknesses.clear();
        pcp.resetAppliedUniforms();
    }
}

Debug::DebugDrawer::DebugDrawer(const DebugDrawer& copy, const osg::CopyOp& copyop)
    : Node(copy, copyop)
    , mCurrentFrame(copy.mCurrentFrame)
    , mPendingDraws(copy.mPendingDraws)
    , mSubmittedDraws(copy.mSubmittedDraws)
    , mPendingActive(copy.mPendingActive)
    , mPendingReady(copy.mPendingReady)
    , mManualSubmission(copy.mManualSubmission)
    , mCustomDebugDrawer(copy.mCustomDebugDrawer)
{
}

Debug::DebugDrawer::DebugDrawer(Shader::ShaderManager& shaderManager)
{
    auto program = shaderManager.getProgram("debug");

    setCullingActive(false);
    osg::StateSet* stateset = getOrCreateStateSet();
    stateset->addUniform(new osg::Uniform("color", osg::Vec3f(1., 1., 1.)));
    stateset->addUniform(new osg::Uniform("trans", osg::Vec3f(0., 0., 0.)));
    stateset->addUniform(new osg::Uniform("rotation", osg::Vec4f(0., 0., 0., 1.)));  // Identity quaternion
    stateset->addUniform(new osg::Uniform("scale", osg::Vec3f(1., 1., 1.)));
    stateset->addUniform(new osg::Uniform("useNormalAsColor", false));
    stateset->addUniform(new osg::Uniform("useAdvancedShader", true));
    stateset->addUniform(new osg::Uniform("shapeType", 0));  // 0=cube/sphere, 1=cylinder

    stateset->setAttributeAndModes(program, osg::StateAttribute::ON);
    stateset->setMode(GL_DEPTH_TEST, GL_TRUE);
    stateset->setMode(GL_CULL_FACE, GL_TRUE);

    auto cubeGeometry = new osg::Geometry;
    cubeGeometry->setSupportsDisplayList(false);
    cubeGeometry->setUseVertexBufferObjects(true);
    generateCube(*cubeGeometry, 1.);

    auto cylinderGeom = new osg::Geometry;
    cylinderGeom->setSupportsDisplayList(false);
    cylinderGeom->setUseVertexBufferObjects(true);
    generateCylinder(*cylinderGeom, 1.0, 1.0, 1., 32);  // radiusTop=1, radiusBottom=1, height=1 (unit cylinder, 32 subdivisions)

    auto wireCube = new osg::Geometry;
    wireCube->setSupportsDisplayList(false);
    wireCube->setUseVertexBufferObjects(true);
    generateWireCube(*wireCube, 1.);

    auto sphereGeom = new osg::Geometry;
    sphereGeom->setSupportsDisplayList(false);
    sphereGeom->setUseVertexBufferObjects(true);
    generateSphere(*sphereGeom, .5, 16, 16);

    auto wireSphereGeom = new osg::Geometry;
    wireSphereGeom->setSupportsDisplayList(false);
    wireSphereGeom->setUseVertexBufferObjects(true);
    generateWireSphere(*wireSphereGeom, .5, 8, 16);

    auto wireCylinderGeom = new osg::Geometry;
    wireCylinderGeom->setSupportsDisplayList(false);
    wireCylinderGeom->setUseVertexBufferObjects(true);
    generateWireCylinder(*wireCylinderGeom, 1.0, 1.0, 1., 32);  // Unit cylinder

    for (std::size_t i = 0; i < mCustomDebugDrawer.size(); i++)
    {
        mCustomDebugDrawer[i] = new DebugCustomDraw();
        mCustomDebugDrawer[i]->setStateSet(stateset);
        mCustomDebugDrawer[i]->mWireCubeGeometry = wireCube;
        mCustomDebugDrawer[i]->mCubeGeometry = cubeGeometry;
        mCustomDebugDrawer[i]->mCylinderGeometry = cylinderGeom;
        mCustomDebugDrawer[i]->mSphereGeometry = sphereGeom;
        mCustomDebugDrawer[i]->mWireSphereGeometry = wireSphereGeom;
        mCustomDebugDrawer[i]->mWireCylinderGeometry = wireCylinderGeom;
    }
}

void Debug::DebugDrawer::traverse(osg::NodeVisitor& nv)
{
    unsigned int newFrame = mCurrentFrame;
    if (auto* stamp = nv.getFrameStamp())
        newFrame = stamp->getFrameNumber();

    if (newFrame != mCurrentFrame)
    {
        mCurrentFrame = newFrame;
        presentPendingDraws();
    }

    mCustomDebugDrawer[getIndexBufferReadFromFrame(mCurrentFrame)]->accept(nv);
}

void Debug::DebugDrawer::addDrawCallToBothBuffers(const DrawCall& draw)
{
    std::lock_guard<std::mutex> lock(mPendingMutex);

    // When not in manual submission mode, start a new buffer automatically on first draw
    if (!mManualSubmission && !mPendingActive)
        mPendingDraws.clear();

    mPendingDraws.push_back(draw);
    mPendingActive = true;

    // Auto-submit mode commits as soon as we have data; manual mode waits for endFrameSubmission
    if (!mManualSubmission)
        mPendingReady = true;
}

void Debug::DebugDrawer::presentPendingDraws()
{
    std::lock_guard<std::mutex> lock(mPendingMutex);

    if (mPendingReady)
    {
        mSubmittedDraws = mPendingDraws;
        mPendingDraws.clear();
        mPendingReady = false;
        mPendingActive = false;
    }

    // Ensure both buffers use the latest submitted content
    mCustomDebugDrawer[0]->mShapesToDraw = mSubmittedDraws;
    mCustomDebugDrawer[1]->mShapesToDraw = mSubmittedDraws;
}

void Debug::DebugDrawer::drawCube(osg::Vec3f mPosition, osg::Vec3f mDims, osg::Vec3f mColor)
{
    addDrawCallToBothBuffers({ mPosition, osg::Quat(), mDims, mColor, 2.0f, DrawShape::Cube });
}

void Debug::DebugDrawer::drawCubeMinMax(osg::Vec3f min, osg::Vec3f max, osg::Vec3f color)
{
    osg::Vec3 dims = max - min;
    osg::Vec3 pos = min + dims * 0.5f;
    drawCube(pos, dims, color);
}

void Debug::DebugDrawer::addDrawCall(const DrawCall& draw)
{
    addDrawCallToBothBuffers(draw);
}

void Debug::DebugDrawer::addLine(const osg::Vec3& start, const osg::Vec3& end, const osg::Vec3 color, float lineThickness)
{
    // Add to both buffers to prevent flickering
    for (int i = 0; i < 2; i++)
    {
        const auto& lines = mCustomDebugDrawer[i]->mLinesToDraw;
        auto vertices = static_cast<osg::Vec3Array*>(lines->getVertexArray());
        auto colors = static_cast<osg::Vec3Array*>(lines->getNormalArray());
        auto primitive = static_cast<osg::DrawArrays*>(lines->getPrimitiveSet(0));

        vertices->push_back(start);
        vertices->push_back(end);
        vertices->dirty();

        colors->push_back(color);
        colors->push_back(color);
        colors->dirty();

        mCustomDebugDrawer[i]->mLineThicknesses.push_back(lineThickness);

        primitive->setCount(static_cast<GLsizei>(vertices->size()));
    }
}
