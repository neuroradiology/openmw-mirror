#ifndef OPENMW_MWRENDER_EASYIK_HPP
#define OPENMW_MWRENDER_EASYIK_HPP

#include <components/debug/debugdraw.hpp>
#include <optional>
#include <osg/MatrixTransform>
#include <osg/Quat>
#include <osg/Vec3>
#include <vector>

class EasyIK
{
public:
    EasyIK(const std::vector<osg::ref_ptr<osg::MatrixTransform>>& armatureBones, const osg::Vec3f& ikTarget,
        int iterations, float tolerance, std::optional<osg::Vec3f> poleDirection, Debug::DebugDrawer* debugDrawer);

    void solveIK();
    void debugDraw();
    void alignFoot(const osg::Vec3f& normal);

private:
    int mNumberOfJoints;
    int mIterations;
    float mTolerance;
    osg::Vec3f mIkTarget; // As a position in world space
    std::optional<osg::Vec3f> mPoleDirection; // As a direction vector in world space
    Debug::DebugDrawer* mDebugDrawer;

    std::vector<osg::ref_ptr<osg::MatrixTransform>> mArmatureBones;
    std::vector<osg::Vec3f> mLocalJointPositions;
    std::vector<osg::Vec3f> mJointPositions;
    std::vector<float> mBoneLengths;
    float mJointChainLength;
    float mDistanceToTarget;

    void initialize();
    void poleConstraint();
    void backward();
    void forward();
};

#endif // OPENMW_MWRENDER_EASYIK_HPP
