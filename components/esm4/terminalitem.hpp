
#include <components/esm/formid.hpp>
#include <cstdint>
#include <vector>

namespace ESM4
{
    class Reader;
    class Writer;

    /** Defines a spell effect. Shared between SPEL (Spells), ALCH
     (Potions) and ENCH (Item enchantments) records
     */
    struct ENAMstruct
    {
        // Magical effect, hard-coded ID
        std::string itemText;
        std::string resultText;
        int32_t flags; // 0 - self, 1 - touch, 2 - target (RangeType enum)
        ESM::FormId displayNote;
        ESM::FormId subMenu;
    };

    /// EffectList, ENAM subrecord
    struct TerminalItem
    {
        std::vector<ENAMstruct> mList;

        /// Load one effect, assumes subrecord name was already read
        void load(ESM4::Reader& esm);
    };

}
