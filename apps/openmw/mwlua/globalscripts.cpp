#include "globalscripts.hpp"

#include <sol/sol.hpp>

#include <components/esm3/activespells.hpp>
#include <components/esm3/loadmgef.hpp>

#include "magicbindings.hpp"
#include "objectvariant.hpp"

namespace MWLua
{
    void GlobalScripts::onSpellEffectAdded(MWMechanics::ActiveSpells::ActiveSpellParams& spellParams,
        ESM::ActiveEffect& effect, const MWWorld::Ptr& caster, const MWWorld::Ptr& target)
    {
        mLua.protectedCall([&](LuaUtil::LuaView& view) {
            sol::object source = caster.isEmpty() ? sol::make_object(view.sol(), sol::lua_nil)
                                                  : sol::make_object(view.sol(), GObject(caster));
            sol::object targetObj = sol::make_object(view.sol(), GObject(target));
            sol::object spellWrapperObj
                = sol::make_object(view.sol(), ActiveSpell{ ObjectVariant(targetObj), spellParams });
            sol::object effectObj = sol::make_object(view.sol(), &effect);
            callEngineHandlers(mOnSpellEffectAddedHandlers, source, targetObj, spellWrapperObj, effectObj);
        });
    }

    void GlobalScripts::onSpellEffectRemoved(const MWWorld::Ptr& caster, const MWWorld::Ptr& target,
        const ESM::RefId& activeSpellId, int effectIndex, const ESM::RefId& effectId, float magnitude)
    {
        mLua.protectedCall([&](LuaUtil::LuaView& view) {
            sol::object source = caster.isEmpty() ? sol::make_object(view.sol(), sol::lua_nil)
                                                  : sol::make_object(view.sol(), GObject(caster));
            sol::object targetObj = sol::make_object(view.sol(), GObject(target));
            sol::table removed = view.sol().create_table();
            removed["activeSpellId"] = activeSpellId.serializeText();
            removed["effectIndex"] = effectIndex;
            removed["id"] = effectId.serializeText();
            removed["magnitude"] = magnitude;
            callEngineHandlers(mOnSpellEffectRemovedHandlers, source, targetObj, removed);
        });
    }
}
