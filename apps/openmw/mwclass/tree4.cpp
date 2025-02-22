#include "tree4.hpp"

#include "../mwrender/objects.hpp"
#include "../mwrender/renderinginterface.hpp"
#include "../mwrender/vismask.hpp"
#include "../mwworld/ptr.hpp"

#include <components/esm4/loadtree.hpp>
#include <components/sceneutil/positionattitudetransform.hpp>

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

            MWWorld::LiveCellRef<ESM4::Tree>* ref = ptr.get<ESM4::Tree>();
            const auto& params = ref->mBase->mParams;
            ptr.getRefData().getBaseNode()->getOrCreateStateSet()->addUniform(
                new osg::Uniform("leafParams", osg::Vec2(params.mLeafAmplitude, params.mLeafFrequency)));

            ptr.getRefData().getBaseNode()->setNodeMask(MWRender::Mask_Static);
        }
    }
}
