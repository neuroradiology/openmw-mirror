#ifndef OPENMW_COMPONENTS_ESM_QUICKKEYS_H
#define OPENMW_COMPONENTS_ESM_QUICKKEYS_H

#include "components/esm/refid.hpp"

#include <vector>

namespace ESM
{
    class ESMReader;
    class ESMWriter;

    namespace Compatibility
    {
        struct QuickKey
        {
            enum class Type : std::uint32_t
            {
                Item = 0,
                Magic = 1,
                MagicItem = 2,
                Unassigned = 3,
                HandToHand = 4,
            };

            int mIndex = -1;
            Type mType;
            RefId mId; // Spell or Item ID
        };

        struct QuickKeys
        {
            std::vector<QuickKey> mKeys;

            void load(ESMReader& esm);
            void save(ESMWriter& esm) const;
        };
    }
}

#endif
