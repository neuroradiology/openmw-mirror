#include "debugbindings.hpp"

#include "context.hpp"
#include "luamanagerimp.hpp"

#include "../mwbase/environment.hpp"
#include "../mwbase/mechanicsmanager.hpp"
#include "../mwbase/world.hpp"

#include "../mwrender/postprocessor.hpp"
#include "../mwrender/renderingmanager.hpp"

#include <components/debug/debugdraw.hpp>
#include <components/resource/resourcesystem.hpp>
#include <components/resource/scenemanager.hpp>
#include <components/shader/shadermanager.hpp>

#include <components/lua/luastate.hpp>
#include <components/lua/utilpackage.hpp>

namespace MWLua
{
    sol::table initDebugPackage(const Context& context)
    {
        auto view = context.sol();
        sol::table api(view, sol::create);

        api["RENDER_MODE"]
            = LuaUtil::makeStrictReadOnly(LuaUtil::tableFromPairs<std::string_view, MWRender::RenderMode>(view,
                {
                    { "CollisionDebug", MWRender::Render_CollisionDebug },
                    { "Wireframe", MWRender::Render_Wireframe },
                    { "Pathgrid", MWRender::Render_Pathgrid },
                    { "Water", MWRender::Render_Water },
                    { "Scene", MWRender::Render_Scene },
                    { "NavMesh", MWRender::Render_NavMesh },
                    { "ActorsPaths", MWRender::Render_ActorsPaths },
                    { "RecastMesh", MWRender::Render_RecastMesh },
                }));

        api["toggleRenderMode"] = [context](MWRender::RenderMode value) {
            context.mLuaManager->addAction([value] { MWBase::Environment::get().getWorld()->toggleRenderMode(value); });
        };

        api["toggleGodMode"] = []() { MWBase::Environment::get().getWorld()->toggleGodMode(); };
        api["isGodMode"] = []() { return MWBase::Environment::get().getWorld()->getGodModeState(); };

        api["toggleAI"] = []() { MWBase::Environment::get().getMechanicsManager()->toggleAI(); };
        api["isAIEnabled"] = []() { return MWBase::Environment::get().getMechanicsManager()->isAIActive(); };

        api["toggleCollision"] = []() { MWBase::Environment::get().getWorld()->toggleCollisionMode(); };
        api["isCollisionEnabled"] = []() {
            auto world = MWBase::Environment::get().getWorld();
            return world->isActorCollisionEnabled(world->getPlayerPtr());
        };

        api["toggleMWScript"] = []() { MWBase::Environment::get().getWorld()->toggleScripts(); };
        api["isMWScriptEnabled"] = []() { return MWBase::Environment::get().getWorld()->getScriptsEnabled(); };

        api["reloadLua"] = []() { MWBase::Environment::get().getLuaManager()->reloadAllScripts(); };

        api["NAV_MESH_RENDER_MODE"]
            = LuaUtil::makeStrictReadOnly(LuaUtil::tableFromPairs<std::string_view, Settings::NavMeshRenderMode>(view,
                {
                    { "AreaType", Settings::NavMeshRenderMode::AreaType },
                    { "UpdateFrequency", Settings::NavMeshRenderMode::UpdateFrequency },
                }));

        api["setNavMeshRenderMode"] = [context](Settings::NavMeshRenderMode value) {
            context.mLuaManager->addAction(
                [value] { MWBase::Environment::get().getWorld()->getRenderingManager()->setNavMeshMode(value); });
        };

        api["triggerShaderReload"] = [context]() {
            context.mLuaManager->addAction([] {
                auto world = MWBase::Environment::get().getWorld();

                world->getRenderingManager()
                    ->getResourceSystem()
                    ->getSceneManager()
                    ->getShaderManager()
                    .triggerShaderReload();
                world->getPostProcessor()->triggerShaderReload();
            });
        };

        api["setShaderHotReloadEnabled"] = [context](bool value) {
            context.mLuaManager->addAction([value] {
                auto world = MWBase::Environment::get().getWorld();
                world->getRenderingManager()
                    ->getResourceSystem()
                    ->getSceneManager()
                    ->getShaderManager()
                    .setHotReloadEnabled(value);
                world->getPostProcessor()->mEnableLiveReload = value;
            });
        };

        // Debug visualization functions
        api["drawCube"] = [](const osg::Vec3f& position, sol::optional<LuaUtil::TransformQ> rotation,
                             sol::optional<osg::Vec3f> size, sol::optional<osg::Vec3f> color, 
                             sol::optional<bool> wireframe, sol::optional<float> lineThickness) {
            osg::Quat rot = rotation.has_value() ? rotation.value().mQ : osg::Quat();
            osg::Vec3f dims = size.value_or(osg::Vec3f(50.f, 50.f, 50.f));
            osg::Vec3f col = color.value_or(osg::Vec3f(1.f, 1.f, 1.f));
            bool wire = wireframe.value_or(false);  // Default to solid
            float thickness = lineThickness.value_or(2.0f);
            if (wire)
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::wireCube(position, rot, dims, col, thickness));
            else
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::cube(position, rot, dims, col, thickness));
        };

        api["drawSphere"] = [](const osg::Vec3f& position, sol::optional<LuaUtil::TransformQ> rotation,
                                 sol::optional<osg::Vec3f> size, sol::optional<osg::Vec3f> color, 
                                 sol::optional<bool> wireframe, sol::optional<float> lineThickness) {
            osg::Quat rot = rotation.has_value() ? rotation.value().mQ : osg::Quat();
            osg::Vec3f dims = size.value_or(osg::Vec3f(50.f, 50.f, 50.f));
            osg::Vec3f col = color.value_or(osg::Vec3f(1.f, 1.f, 1.f));
            bool wire = wireframe.value_or(false);
            float thickness = lineThickness.value_or(2.0f);
            if (wire)
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::wireSphere(position, rot, dims, col, thickness));
            else
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::sphere(position, rot, dims, col, thickness));
        };

        api["drawCylinder"] = [](const osg::Vec3f& position, sol::optional<LuaUtil::TransformQ> rotation,
                                   sol::optional<osg::Vec3f> size, sol::optional<osg::Vec3f> color, 
                                   sol::optional<bool> wireframe, sol::optional<float> lineThickness) {
            osg::Quat rot = rotation.has_value() ? rotation.value().mQ : osg::Quat();
            osg::Vec3f dims = size.value_or(osg::Vec3f(50.f, 50.f, 50.f));
            osg::Vec3f col = color.value_or(osg::Vec3f(1.f, 1.f, 1.f));
            bool wire = wireframe.value_or(false);
            float thickness = lineThickness.value_or(2.0f);
            if (wire)
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::wireCylinder(position, rot, dims, col, thickness));
            else
                MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addDrawCall(
                    Debug::DrawCall::cylinder(position, rot, dims, col, thickness));
        };

        api["drawLine"] = [](const osg::Vec3f& start, const osg::Vec3f& end, sol::optional<osg::Vec3f> color, sol::optional<float> lineThickness) {
            osg::Vec3f col = color.value_or(osg::Vec3f(1.f, 1.f, 1.f));
            float thickness = lineThickness.value_or(2.0f);
            MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().addLine(start, end, col, thickness);
        };

        api["beginFrame"] = []() {
            MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().beginFrameSubmission();
        };

        api["endFrame"] = []() {
            MWBase::Environment::get().getWorld()->getRenderingManager()->getDebugDrawer().endFrameSubmission();
        };

        // Color constants
        sol::table colors(view, sol::create);
        colors["white"] = osg::Vec3f(1.f, 1.f, 1.f);
        colors["red"] = osg::Vec3f(1.f, 0.f, 0.f);
        colors["green"] = osg::Vec3f(0.f, 1.f, 0.f);
        colors["blue"] = osg::Vec3f(0.f, 0.f, 1.f);
        colors["yellow"] = osg::Vec3f(1.f, 1.f, 0.f);
        colors["cyan"] = osg::Vec3f(0.f, 1.f, 1.f);
        colors["magenta"] = osg::Vec3f(1.f, 0.f, 1.f);
        colors["black"] = osg::Vec3f(0.f, 0.f, 0.f);
        colors["darkGrey"] = osg::Vec3f(0.25f, 0.25f, 0.25f);
        api["COLOR"] = LuaUtil::makeStrictReadOnly(colors);

        return LuaUtil::makeReadOnly(api);
    }
}
