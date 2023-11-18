#ifndef OPENMW_MWPHYSICS_MOVEMENTSOLVER_H
#define OPENMW_MWPHYSICS_MOVEMENTSOLVER_H

#include <osg/Vec3f>

#include <components/misc/constants.hpp>

class btCollisionWorld;

namespace MWWorld
{
    class Ptr;
}

namespace MWPhysics
{
    /// Vector projection
    static inline osg::Vec3f project(const osg::Vec3f& u, const osg::Vec3f& v)
    {
        return v * (u * v);
    }

    /// Vector rejection
    static inline osg::Vec3f reject(const osg::Vec3f& direction, const osg::Vec3f& planeNormal)
    {
        return direction - project(direction, planeNormal);
    }

    template <class Vec3>
    static bool isWalkableSlope(const Vec3& normal, float maxWalkableSlope)
    {
        static const float sMaxSlopeCos = std::cos(osg::DegreesToRadians(maxWalkableSlope));
        return (normal.z() > sMaxSlopeCos);
    }

    class Actor;
    struct ActorFrameData;
    struct ProjectileFrameData;
    struct WorldFrameData;
    struct ActorMoveParams
    {
        // In degrees
        bool mIsFlying = false;
        bool mIsAquatic = false;
        bool mIsAffectedByStorm = false;
        float mMaxWalkableSlope = 0.0f;
        float mStepSizeUp = 0.0f;
        float mStepSizeDown = 0.0f;
    };

    class MovementSolver
    {
    public:
        static osg::Vec3f traceDown(const MWWorld::Ptr& ptr, const osg::Vec3f& position, Actor* actor,
            btCollisionWorld* collisionWorld, float maxHeight);
        static void move(
            ActorFrameData& actor, float time, const btCollisionWorld* collisionWorld, const WorldFrameData& worldData);
        static void move(ActorFrameData& actor, osg::Vec3f velocity, float time, const btCollisionWorld* collisionWorld,
            const WorldFrameData& worldData, const ActorMoveParams& moveParams);
        static void move(ProjectileFrameData& projectile, float time, const btCollisionWorld* collisionWorld);
        static void unstuck(ActorFrameData& actor, const btCollisionWorld* collisionWorld);
    };
}

#endif
