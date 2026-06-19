#include "box.hpp"

#include <cmath>

#include <osg/BoundingBox>

namespace LuaUtil
{
    Box::Box(const osg::Vec3f& center, const osg::Vec3f& halfSize, const osg::Quat& rotation)
        : mCenter(center)
        , mHalfSize(halfSize)
        , mRotation(rotation)
    {
    }

    Box::Box(const osg::Matrix& transform)
    {
        osg::Quat _;
        transform.decompose(mCenter, mRotation, mHalfSize, _);
    }

    std::array<osg::Vec3f, 8> Box::vertices() const
    {
        return {
            mCenter + mRotation * osg::Vec3f(-mHalfSize.x(), -mHalfSize.y(), -mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(mHalfSize.x(), -mHalfSize.y(), -mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(mHalfSize.x(), mHalfSize.y(), -mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(-mHalfSize.x(), mHalfSize.y(), -mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(-mHalfSize.x(), -mHalfSize.y(), mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(mHalfSize.x(), -mHalfSize.y(), mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(mHalfSize.x(), mHalfSize.y(), mHalfSize.z()),
            mCenter + mRotation * osg::Vec3f(-mHalfSize.x(), mHalfSize.y(), mHalfSize.z()),
        };
    }

    osg::Matrix Box::asTransform() const
    {
        osg::Matrix transform;
        transform.preMultTranslate(mCenter);
        transform.preMultRotate(mRotation);
        transform.preMultScale(mHalfSize);
        return transform;
    }

    bool Box::intersects(const Box& other) const
    {
        constexpr float epsilon = 1e-6f;

        const osg::Vec3f au[3] = {
            mRotation * osg::Vec3f(1, 0, 0),
            mRotation * osg::Vec3f(0, 1, 0),
            mRotation * osg::Vec3f(0, 0, 1),
        };
        const osg::Vec3f bu[3] = {
            other.mRotation * osg::Vec3f(1, 0, 0),
            other.mRotation * osg::Vec3f(0, 1, 0),
            other.mRotation * osg::Vec3f(0, 0, 1),
        };

        float r[3][3];
        float absR[3][3];
        for (int i = 0; i < 3; ++i)
            for (int j = 0; j < 3; ++j)
            {
                r[i][j] = au[i] * bu[j];
                absR[i][j] = std::abs(r[i][j]) + epsilon;
            }

        const osg::Vec3f tWorld = other.mCenter - mCenter;
        const float t[3] = { tWorld * au[0], tWorld * au[1], tWorld * au[2] };
        const float a[3] = { mHalfSize.x(), mHalfSize.y(), mHalfSize.z() };
        const float b[3] = { other.mHalfSize.x(), other.mHalfSize.y(), other.mHalfSize.z() };

        for (int i = 0; i < 3; ++i)
        {
            const float ra = a[i];
            const float rb = b[0] * absR[i][0] + b[1] * absR[i][1] + b[2] * absR[i][2];
            if (std::abs(t[i]) > ra + rb)
                return false;
        }

        for (int j = 0; j < 3; ++j)
        {
            const float ra = a[0] * absR[0][j] + a[1] * absR[1][j] + a[2] * absR[2][j];
            const float rb = b[j];
            if (std::abs(t[0] * r[0][j] + t[1] * r[1][j] + t[2] * r[2][j]) > ra + rb)
                return false;
        }

        if (std::abs(t[2] * r[1][0] - t[1] * r[2][0])
            > a[1] * absR[2][0] + a[2] * absR[1][0] + b[1] * absR[0][2] + b[2] * absR[0][1])
            return false;
        if (std::abs(t[2] * r[1][1] - t[1] * r[2][1])
            > a[1] * absR[2][1] + a[2] * absR[1][1] + b[0] * absR[0][2] + b[2] * absR[0][0])
            return false;
        if (std::abs(t[2] * r[1][2] - t[1] * r[2][2])
            > a[1] * absR[2][2] + a[2] * absR[1][2] + b[0] * absR[0][1] + b[1] * absR[0][0])
            return false;
        if (std::abs(t[0] * r[2][0] - t[2] * r[0][0])
            > a[0] * absR[2][0] + a[2] * absR[0][0] + b[1] * absR[1][2] + b[2] * absR[1][1])
            return false;
        if (std::abs(t[0] * r[2][1] - t[2] * r[0][1])
            > a[0] * absR[2][1] + a[2] * absR[0][1] + b[0] * absR[1][2] + b[2] * absR[1][0])
            return false;
        if (std::abs(t[0] * r[2][2] - t[2] * r[0][2])
            > a[0] * absR[2][2] + a[2] * absR[0][2] + b[0] * absR[1][1] + b[1] * absR[1][0])
            return false;
        if (std::abs(t[1] * r[0][0] - t[0] * r[1][0])
            > a[0] * absR[1][0] + a[1] * absR[0][0] + b[1] * absR[2][2] + b[2] * absR[2][1])
            return false;
        if (std::abs(t[1] * r[0][1] - t[0] * r[1][1])
            > a[0] * absR[1][1] + a[1] * absR[0][1] + b[0] * absR[2][2] + b[2] * absR[2][0])
            return false;
        if (std::abs(t[1] * r[0][2] - t[0] * r[1][2])
            > a[0] * absR[1][2] + a[1] * absR[0][2] + b[0] * absR[2][1] + b[1] * absR[2][0])
            return false;

        return true;
    }

    bool Box::intersectsAABB(const Box& other) const
    {
        const osg::BoundingBox a(mCenter - mHalfSize, mCenter + mHalfSize);
        const osg::BoundingBox b(other.mCenter - other.mHalfSize, other.mCenter + other.mHalfSize);
        return a.intersects(b);
    }

    bool Box::contains(const osg::Vec3f& point) const
    {
        const osg::Vec3f local = mRotation.inverse() * (point - mCenter);
        return std::abs(local.x()) <= mHalfSize.x() && std::abs(local.y()) <= mHalfSize.y()
            && std::abs(local.z()) <= mHalfSize.z();
    }

    bool Box::operator==(const Box& other) const
    {
        return mCenter == other.mCenter && mHalfSize == other.mHalfSize && mRotation == other.mRotation;
    }
}
