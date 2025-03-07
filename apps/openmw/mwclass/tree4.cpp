#include "tree4.hpp"

#include <components/esm4/loadtree.hpp>
#include <components/sceneutil/positionattitudetransform.hpp>

#include "../mwrender/objects.hpp"
#include "../mwrender/renderinginterface.hpp"
#include "../mwrender/vismask.hpp"
#include "../mwworld/ptr.hpp"

namespace
{
    class LeafParamsAssigner : public osg::NodeVisitor
    {
    public:
        LeafParamsAssigner(const MWWorld::LiveCellRef<ESM4::Tree>* treeRef)
            : osg::NodeVisitor(TRAVERSE_ALL_CHILDREN)
            , mTreeRef(treeRef)
            , mVertexAttrib(new osg::Vec3Array(1))
            , mTimeOffset(Misc::Rng::roll0to99())
        {
            mVertexAttrib->at(0) = osg::Vec3f(
                mTreeRef->mBase->mParams.mLeafAmplitude, mTreeRef->mBase->mParams.mLeafFrequency, mTimeOffset);
        }

        void apply(osg::Geometry& geometry) override
        {
            geometry.setVertexAttribArray(7, mVertexAttrib, osg::Array::BIND_OVERALL);

            traverse(geometry);
        }

        const MWWorld::LiveCellRef<ESM4::Tree>* mTreeRef = nullptr;
        osg::ref_ptr<osg::Vec3Array> mVertexAttrib = nullptr;
        float mTimeOffset = 0.f;
    };
}

namespace MWClass
{
    ESM4Tree::ESM4Tree()
        : MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>(ESM4::Tree::sRecordId)
    {
    }

    void ESM4Tree ::insertObjectRendering(
        const MWWorld::Ptr& ptr, const std::string& model, MWRender::RenderingInterface& renderingInterface) const
    {
        if (!model.empty())
        {
            renderingInterface.getObjects().insertModel(ptr, model);

            LeafParamsAssigner nv{ ptr.get<ESM4::Tree>() };
            ptr.getRefData().getBaseNode()->accept(nv);

            ptr.getRefData().getBaseNode()->setNodeMask(MWRender::Mask_Static);
        }
    }
}
