#ifndef OPENMW_COMPONENTS_DEBUG_DEBUGDRAW_H
#define OPENMW_COMPONENTS_DEBUG_DEBUGDRAW_H

#include <osg/Drawable>
#include <osg/Vec3>
#include <osg/Quat>
#include <osg/ref_ptr>

#include <array>
#include <memory>
#include <mutex>
#include <vector>

namespace osg
{
    class Group;
    class Geometry;
    class Geometry;
    class RenderInfo;
}
namespace Shader
{
    class ShaderManager;
}

namespace Debug
{
    static const osg::Vec3f colorWhite = osg::Vec3(1., 1., 1.);
    static const osg::Vec3f colorRed = osg::Vec3(1., 0., 0.);
    static const osg::Vec3f colorBlue = osg::Vec3(0., 0., 1.);
    static const osg::Vec3f colorGreen = osg::Vec3(0., 1., 0.);
    static const osg::Vec3f colorMagenta = osg::Vec3(1., 0., 1.);
    static const osg::Vec3f colorYellow = osg::Vec3(1., 1., 0.);
    static const osg::Vec3f colorCyan = osg::Vec3(0., 1., 1.);
    static const osg::Vec3f colorBlack = osg::Vec3(0., 0., 0.);
    static const osg::Vec3f colorDarkGrey = osg::Vec3(0.25, 0.25, 0.25);

    class DebugDrawCallback;

    enum class DrawShape
    {
        Cube,
        Cylinder,
        Sphere,
        WireCube,
        WireCylinder,
        WireSphere,
    };

    struct DrawCall
    {
        osg::Vec3f mPosition;
        osg::Quat mRotation;
        osg::Vec3f mDims;
        osg::Vec3f mColor;
        float mLineThickness;

        DrawShape mDrawShape;

        static DrawCall cube(osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::Cube };
        }
        static DrawCall cylinder(
            osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::Cylinder };
        }
        static DrawCall sphere(
            osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::Sphere };
        }
        static DrawCall wireCube(
            osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::WireCube };
        }
        static DrawCall wireCylinder(
            osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::WireCylinder };
        }
        static DrawCall wireSphere(
            osg::Vec3f pos, osg::Quat rot = osg::Quat(), osg::Vec3 dims = osg::Vec3(50., 50., 50.), osg::Vec3 color = colorWhite, float lineThickness = 2.0f)
        {
            return { pos, rot, dims, color, lineThickness, DrawShape::WireSphere };
        }
    };

    class DebugCustomDraw : public osg::Drawable
    {
    public:
        DebugCustomDraw();
        DebugCustomDraw(const DebugCustomDraw& copy, const osg::CopyOp& copyop);

        META_Node(Debug, DebugCustomDraw)

        mutable std::vector<DrawCall> mShapesToDraw;
        osg::ref_ptr<osg::Geometry> mLinesToDraw;
        mutable std::vector<float> mLineThicknesses;

        osg::ref_ptr<osg::Geometry> mCubeGeometry;
        osg::ref_ptr<osg::Geometry> mCylinderGeometry;
        osg::ref_ptr<osg::Geometry> mSphereGeometry;
        osg::ref_ptr<osg::Geometry> mWireCubeGeometry;
        osg::ref_ptr<osg::Geometry> mWireCylinderGeometry;
        osg::ref_ptr<osg::Geometry> mWireSphereGeometry;

        virtual void drawImplementation(osg::RenderInfo&) const override;
    };

    struct DebugDrawer : public osg::Node
    {
        DebugDrawer() = default;
        DebugDrawer(const DebugDrawer& copy, const osg::CopyOp& copyop);
        DebugDrawer(Shader::ShaderManager& shaderManager);

        META_Node(Debug, DebugDrawer)

        void traverse(osg::NodeVisitor& nv) override;

        void drawCube(
            osg::Vec3f mPosition, osg::Vec3f mDims = osg::Vec3(50., 50., 50.), osg::Vec3f mColor = colorWhite);
        void drawCubeMinMax(osg::Vec3f min, osg::Vec3f max, osg::Vec3f mColor = colorWhite);
        void addDrawCall(const DrawCall& draw);
        void beginFrameSubmission();
        void endFrameSubmission();
        void presentPendingDraws();
        void addLine(const osg::Vec3& start, const osg::Vec3& end, const osg::Vec3 color = colorWhite, float lineThickness = 2.0f);
        
    private:
        void addDrawCallToBothBuffers(const DrawCall& draw);

    private:
        unsigned int mCurrentFrame = 0;
        mutable std::vector<DrawCall> mPendingDraws;      // Draws written by Lua this frame
        mutable std::vector<DrawCall> mSubmittedDraws;    // Last committed draws, used while rendering
        mutable bool mPendingActive = false;              // Whether Lua has started issuing draws this frame
        mutable bool mPendingReady = false;               // Whether pending data is ready to commit
        mutable bool mManualSubmission = false;           // True while inside explicit begin/end submission
        mutable std::mutex mPendingMutex;                 // Protect pending/submitted buffers

        std::array<osg::ref_ptr<DebugCustomDraw>, 2> mCustomDebugDrawer;
    };
}
#endif // !
