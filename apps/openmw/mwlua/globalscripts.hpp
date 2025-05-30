#ifndef MWLUA_GLOBALSCRIPTS_H
#define MWLUA_GLOBALSCRIPTS_H

#include <components/lua/luastate.hpp>
#include <components/lua/scriptscontainer.hpp>

#include "object.hpp"

namespace MWLua
{

    class GlobalScripts : public LuaUtil::ScriptsContainer
    {
    public:
        GlobalScripts(LuaUtil::LuaState* lua)
            : LuaUtil::ScriptsContainer(lua, "Global")
        {
            registerEngineHandlers({
                &mObjectActiveHandlers,
                &mActorActiveHandlers,
                &mItemActiveHandlers,
                &mNewGameHandlers,
                &mPlayerAddedHandlers,
                &mOnActivateHandlers,
                &mOnUseItemHandlers,
                &mOnNewExteriorHandlers,
                &mOnProjectileHit,
            });
        }

        void newGameStarted() { callEngineHandlers(mNewGameHandlers); }
        void objectActive(const GObject& obj) { callEngineHandlers(mObjectActiveHandlers, obj); }
        void actorActive(const GObject& obj) { callEngineHandlers(mActorActiveHandlers, obj); }
        void itemActive(const GObject& obj) { callEngineHandlers(mItemActiveHandlers, obj); }
        void playerAdded(const GObject& obj) { callEngineHandlers(mPlayerAddedHandlers, obj); }
        void onActivate(const GObject& obj, const GObject& actor)
        {
            callEngineHandlers(mOnActivateHandlers, obj, actor);
        }
        void onUseItem(const GObject& obj, const GObject& actor, bool force)
        {
            callEngineHandlers(mOnUseItemHandlers, obj, actor, force);
        }
        void onNewExterior(const GCell& cell) { callEngineHandlers(mOnNewExteriorHandlers, cell); }
        void OnProjectileHit(std::string_view id, const GObject& target, const osg::Vec3f& hitPos,
            const osg::Vec3f& hitNormal, const osg::Vec3f& hitVelocity, bool hitWater)
        {
            mLua.protectedCall([&](LuaUtil::LuaView& view) {
                sol::table impactResult = view.newTable();
                if (!target.ptrOrEmpty().isEmpty())
                {
                    impactResult["hit"] = true;
                    impactResult["hitObject"] = target;
                }
                else
                    impactResult["hit"] = false;
                impactResult["hitPos"] = hitPos;
                impactResult["hitNormal"] = hitNormal;
                impactResult["hitVelocity"] = hitVelocity;
                impactResult["hitWater"] = hitWater;
                callEngineHandlers(mOnProjectileHit, id, impactResult);
            });
        }

    private:
        EngineHandlerList mObjectActiveHandlers{ "onObjectActive" };
        EngineHandlerList mActorActiveHandlers{ "onActorActive" };
        EngineHandlerList mItemActiveHandlers{ "onItemActive" };
        EngineHandlerList mNewGameHandlers{ "onNewGame" };
        EngineHandlerList mPlayerAddedHandlers{ "onPlayerAdded" };
        EngineHandlerList mOnActivateHandlers{ "onActivate" };
        EngineHandlerList mOnUseItemHandlers{ "_onUseItem" };
        EngineHandlerList mOnNewExteriorHandlers{ "onNewExterior" };
        EngineHandlerList mOnProjectileHit{ "onProjectileHit" };
    };

}

#endif // MWLUA_GLOBALSCRIPTS_H
