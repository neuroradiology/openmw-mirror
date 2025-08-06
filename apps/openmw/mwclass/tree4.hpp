#ifndef OPENW_MWCLASS_TREE4
#define OPENW_MWCLASS_TREE4

#include "../mwworld/registeredclass.hpp"

#include "esm4base.hpp"

namespace MWClass
{
    class ESM4Tree : public MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>
    {
        friend MWWorld::RegisteredClass<ESM4Tree, ESM4Base<ESM4::Tree>>;

        ESM4Tree();

    public:
        void insertObjectRendering(const MWWorld::Ptr& ptr, const std::string& model,
            MWRender::RenderingInterface& renderingInterface) const override;
        ///< Add reference into a cell for rendering
    };
}
#endif
