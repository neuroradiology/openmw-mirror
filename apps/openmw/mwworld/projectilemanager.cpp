#include "projectilemanager.hpp"

#include <memory>
#include <optional>

#include <osg/PositionAttitudeTransform>

#include <components/debug/debuglog.hpp>

#include <components/esm3/actoridconverter.hpp>
#include <components/esm3/esmreader.hpp>
#include <components/esm3/esmwriter.hpp>
#include <components/esm3/loadench.hpp>
#include <components/esm3/loadmgef.hpp>
#include <components/esm3/loadrace.hpp>
#include <components/esm3/projectilestate.hpp>

#include <components/esm/quaternion.hpp>
#include <components/esm/vector3.hpp>

#include <components/misc/constants.hpp>
#include <components/misc/convert.hpp>
#include <components/misc/resourcehelpers.hpp>

#include <components/resource/resourcesystem.hpp>
#include <components/resource/scenemanager.hpp>

#include <components/sceneutil/controller.hpp>
#include <components/sceneutil/lightmanager.hpp>
#include <components/sceneutil/nodecallback.hpp>
#include <components/sceneutil/visitor.hpp>

#include <components/settings/values.hpp>

#include "../mwworld/class.hpp"
#include "../mwworld/esmstore.hpp"
#include "../mwworld/inventorystore.hpp"
#include "../mwworld/manualref.hpp"
#include "../mwworld/worldmodel.hpp"

#include "../mwbase/environment.hpp"
#include "../mwbase/luamanager.hpp"
#include "../mwbase/soundmanager.hpp"
#include "../mwbase/windowmanager.hpp"
#include "../mwbase/world.hpp"

#include "../mwmechanics/actorutil.hpp"
#include "../mwmechanics/combat.hpp"
#include "../mwmechanics/creaturestats.hpp"

#include "../mwrender/animation.hpp"
#include "../mwrender/renderingmanager.hpp"
#include "../mwrender/util.hpp"
#include "../mwrender/vismask.hpp"

#include "../mwsound/sound.hpp"

#include "../mwphysics/physicssystem.hpp"
#include "../mwphysics/projectile.hpp"

namespace
{
    VFS::Path::Normalized getModelPath(const ESM::RefId& id)
    {
        MWWorld::ManualRef ref(*MWBase::Environment::get().getESMStore(), id);
        MWWorld::Ptr ptr = ref.getPtr();
        return ptr.getClass().getCorrectedModel(ptr);
    }

    osg::Quat lookAt(const osg::Vec3f& pos)
    {
        // Rotate the forward vector towards the position (used for gravity-affected projectiles)
        // Can't use Quat::makeRotate as the shortest angle contains undesirable local roll
        const float dist = pos.length();
        if (dist < 1e-4f)
            return {};

        const osg::Vec3f dir = pos / dist;
        osg::Vec3f right = dir ^ osg::Z_AXIS;
        if (right.normalize() < 1e-4f)
            right = osg::X_AXIS;

        const osg::Vec3f up = right ^ dir;

        osg::Matrixf mat(right.x(), right.y(), right.z(), 0.f, dir.x(), dir.y(), dir.z(), 0.f, up.x(), up.y(), up.z(),
            0.f, 0.f, 0.f, 0.f, 1.f);

        osg::Quat orient;
        orient.set(mat);
        return orient;
    }
}

namespace MWWorld
{

    ProjectileManager::ProjectileManager(osg::Group* parent, Resource::ResourceSystem* resourceSystem,
        MWRender::RenderingManager* rendering, MWPhysics::PhysicsSystem* physics)
        : mParent(parent)
        , mResourceSystem(resourceSystem)
        , mRendering(rendering)
        , mPhysics(physics)
        , mCleanupTimer(0.0f)
    {
    }

    /// Rotates an osg::PositionAttitudeTransform over time.
    class RotateCallback : public SceneUtil::NodeCallback<RotateCallback, osg::PositionAttitudeTransform*>
    {
    public:
        RotateCallback(const osg::Vec3f& axis = osg::Vec3f(0, -1, 0), float rotateSpeed = osg::PI * 2)
            : mAxis(axis)
            , mRotateSpeed(rotateSpeed)
        {
        }

        void operator()(osg::PositionAttitudeTransform* node, osg::NodeVisitor* nv)
        {
            double time = nv->getFrameStamp()->getSimulationTime();

            osg::Quat orient = osg::Quat(time * mRotateSpeed, mAxis);
            node->setAttitude(orient);

            traverse(node, nv);
        }

    private:
        osg::Vec3f mAxis;
        float mRotateSpeed;
    };

    void ProjectileManager::createModel(State& state, VFS::Path::NormalizedView model, const osg::Vec3f& pos,
        const osg::Quat& orient, RotateCallback* rotate, std::optional<osg::Vec4> lightDiffuseColor,
        std::optional<osg::Vec4> glow, std::optional<std::string> texture)
    {
        state.mNode = new osg::PositionAttitudeTransform;
        state.mNode->setNodeMask(MWRender::Mask_Effect);
        state.mNode->setPosition(pos);
        state.mNode->setAttitude(orient);

        osg::Group* attachTo = state.mNode;

        if (rotate)
        {
            osg::ref_ptr<osg::PositionAttitudeTransform> rotateNode(new osg::PositionAttitudeTransform);
            rotateNode->addUpdateCallback(rotate);
            state.mNode->addChild(rotateNode);
            attachTo = rotateNode;
        }

        osg::ref_ptr<osg::Node> projectile = mResourceSystem->getSceneManager()->getInstance(model, attachTo);

        for (const auto& attachment : state.mAttachments)
        {
            SceneUtil::FindByNameVisitor findVisitor(attachment.first);
            attachTo->accept(findVisitor);
            if (findVisitor.mFoundNode)
                mResourceSystem->getSceneManager()->getInstance(attachment.second, findVisitor.mFoundNode);
        }

        if (lightDiffuseColor)
        {
            osg::ref_ptr<osg::Light> projectileLight(new osg::Light);
            projectileLight->setAmbient(osg::Vec4(1.0f, 1.0f, 1.0f, 1.0f));
            projectileLight->setDiffuse(lightDiffuseColor.value());
            projectileLight->setSpecular(osg::Vec4(0.0f, 0.0f, 0.0f, 0.0f));
            projectileLight->setConstantAttenuation(0.f);
            projectileLight->setLinearAttenuation(0.1f);
            projectileLight->setQuadraticAttenuation(0.f);
            projectileLight->setPosition(osg::Vec4(pos, 1.0));

            SceneUtil::LightSource* projectileLightSource = new SceneUtil::LightSource;
            projectileLightSource->setNodeMask(MWRender::Mask_Lighting);
            projectileLightSource->setRadius(66.f);

            state.mNode->addChild(projectileLightSource);
            projectileLightSource->setLight(projectileLight);
        }

        state.mNode->addCullCallback(new SceneUtil::LightListCallback);

        mParent->addChild(state.mNode);

        state.mEffectAnimationTime = std::make_shared<MWRender::EffectAnimationTime>();

        SceneUtil::AssignControllerSourcesVisitor assignVisitor(state.mEffectAnimationTime);
        state.mNode->accept(assignVisitor);

        if (texture)
        {
            MWRender::overrideFirstRootTexture(VFS::Path::toNormalized(texture.value()), mResourceSystem, *projectile);
        }

        if (glow)
            SceneUtil::addEnchantedGlow(state.mNode, mResourceSystem, glow.value());
    }

    void ProjectileManager::update(State& state, float duration)
    {
        state.mEffectAnimationTime->addTime(duration);
    }

    void ProjectileManager::launchProjectile(const Ptr& actor, const ConstPtr& projectile, const osg::Vec3f& pos,
        const osg::Quat& orient, const Ptr& bow, float speed, float attackStrength)
    {
        ProjectileState state;
        MWBase::Environment::get().getWorldModel()->registerPtr(actor);
        state.mCaster = actor.getCellRef().getRefNum();
        state.mBowId = bow.getCellRef().getRefId();
        state.mVelocity = orient * osg::Vec3f(0, 1, 0) * speed;
        state.mProjectileId = projectile.getCellRef().getRefId();
        state.mCasterHandle = actor;
        state.mAttackStrength = attackStrength;

        std::optional<osg::Vec4> glow = std::nullopt;
        if (!projectile.getClass().getEnchantment(projectile).empty())
            glow = projectile.getClass().getEnchantmentColor(projectile);

        VFS::Path::Normalized model = getModelPath(state.mProjectileId);
        createModel(state, model, pos, orient, nullptr, std::nullopt, glow);

        state.mPhysicsId = mPhysics->addProjectile(actor, pos, model, 1.f);
        state.mToDelete = false;
        mProjectiles.push_back(state);
    }

    void ProjectileManager::launchLuaProjectile(const LuaProjectileSpecification& spec)
    {
        LuaProjectileState state;
        MWBase::Environment::get().getWorldModel()->registerPtr(spec.mCaster);
        state.mCaster = spec.mCaster.getCellRef().getRefNum();
        state.mId = spec.mId;
        state.mCasterHandle = spec.mCaster;
        state.mVelocity = spec.mOrientation * osg::Vec3f(0, 1, 0);
        if (spec.mSpeed)
            state.mVelocity *= spec.mSpeed.value();
        state.mRemoveOnCasterDeath = spec.mRemoveOnCasterDeath;
        state.mGravityMultiplier = spec.mGravityMultiplier;

        RotateCallback* rotate = nullptr;
        if (spec.mRotateSpeed && spec.mRotateAxis)
        {
            rotate = new RotateCallback(spec.mRotateAxis.value(), spec.mRotateSpeed.value());
            state.mRotateAxis = spec.mRotateAxis;
            state.mRotateSpeed = spec.mRotateSpeed;
        }

        state.mModel = spec.mModel;
        state.mAttachments = spec.mAttachments;
        state.mLightDiffuseColor = spec.mLightDiffuseColor;
        state.mGlowColor = spec.mGlowColor;
        state.mTexture = spec.mTexture;
        createModel(state, state.mModel, spec.mOrigin, spec.mOrientation, rotate, spec.mLightDiffuseColor,
            spec.mGlowColor, spec.mTexture);

        MWBase::SoundManager* sndMgr = MWBase::Environment::get().getSoundManager();
        state.mSoundIds = spec.mSoundIds;
        for (const auto& soundid : state.mSoundIds)
        {
            MWBase::Sound* sound
                = sndMgr->playSound3D(spec.mOrigin, soundid, 1.0f, 1.0f, MWSound::Type::Sfx, MWSound::PlayMode::Loop);
            if (sound)
                state.mSounds.push_back(sound);
        }

        state.mRadius = spec.mRadius;
        state.mPhysicsId = mPhysics->addProjectile(spec.mCaster, spec.mOrigin, state.mModel, spec.mRadius);
        state.mToDelete = false;
        mLuaProjectiles.push_back(state);
    }

    void ProjectileManager::updateCasters()
    {
        for (auto& state : mProjectiles)
        {
            mPhysics->setCaster(state.mPhysicsId, state.getCaster());
        }

        for (auto& state : mLuaProjectiles)
        {
            auto caster = state.getCaster();
            if (!caster.isEmpty())
                mPhysics->setCaster(state.mPhysicsId, state.getCaster());
        }
    }

    void ProjectileManager::update(float dt)
    {
        periodicCleanup(dt);
        moveProjectiles(dt);
        moveLuaProjectiles(dt);
    }

    void ProjectileManager::periodicCleanup(float dt)
    {
        mCleanupTimer -= dt;
        if (mCleanupTimer <= 0.0f)
        {
            mCleanupTimer = 2.0f;

            auto isCleanable = [](const ProjectileManager::State& state) -> bool {
                const float farawayThreshold = 72000.0f;
                osg::Vec3 playerPos = MWMechanics::getPlayer().getRefData().getPosition().asVec3();
                return (state.mNode->getPosition() - playerPos).length2() >= farawayThreshold * farawayThreshold;
            };

            for (auto& projectileState : mProjectiles)
            {
                if (isCleanable(projectileState))
                    cleanupProjectile(projectileState);
            }

            for (auto& luaProjectileState : mLuaProjectiles)
            {
                if (isCleanable(luaProjectileState))
                    cleanupLuaProjectile(luaProjectileState);
            }
        }
    }

    void ProjectileManager::moveLuaProjectiles(float dt)
    {
        for (auto& state : mLuaProjectiles)
        {
            if (state.mToDelete)
                continue;

            auto* projectile = mPhysics->getProjectile(state.mPhysicsId);
            if (!projectile->isActive())
                continue;

            MWWorld::Ptr caster = state.getCaster();
            if (state.mRemoveOnCasterDeath && !caster.isEmpty() && caster.getClass().isActor())
            {
                // If the actor caster is gone, the magic bolt needs to be removed from the scene during the next frame.
                if (caster.getCellRef().getCount() <= 0 || caster.getClass().getCreatureStats(caster).isDead())
                {
                    cleanupLuaProjectile(state);
                    continue;
                }
            }

            if (state.mGravityMultiplier)
            {
                state.mVelocity
                    -= osg::Vec3f(
                           0, 0, Constants::GravityConst * Constants::UnitsPerMeter * state.mGravityMultiplier.value())
                    * dt;
            }
            projectile->setVelocity(state.mVelocity);

            update(state, dt);

            for (const auto& sound : state.mSounds)
            {
                sound->setVelocity(state.mVelocity);
            }

            // For AI actors, get combat targets to use in the ray cast. Only those targets will return a positive hit
            // result.
            std::vector<MWWorld::Ptr> targetActors;
            if (!caster.isEmpty() && caster.getClass().isActor() && caster != MWMechanics::getPlayer())
                caster.getClass().getCreatureStats(caster).getAiSequence().getCombatTargets(targetActors);
            projectile->setValidTargets(targetActors);
        }
    }

    void ProjectileManager::moveProjectiles(float duration)
    {
        for (auto& projectileState : mProjectiles)
        {
            if (projectileState.mToDelete)
                continue;

            auto* projectile = mPhysics->getProjectile(projectileState.mPhysicsId);
            if (!projectile->isActive())
                continue;
            // gravity constant - must be way lower than the gravity affecting actors, since we're not
            // simulating aerodynamics at all
            projectileState.mVelocity
                -= osg::Vec3f(0, 0, Constants::GravityConst * Constants::UnitsPerMeter * 0.1f) * duration;

            projectile->setVelocity(projectileState.mVelocity);

            projectileState.mNode->setAttitude(lookAt(projectileState.mVelocity));

            update(projectileState, duration);

            MWWorld::Ptr caster = projectileState.getCaster();

            // For AI actors, get combat targets to use in the ray cast. Only those targets will return a positive hit
            // result.
            std::vector<MWWorld::Ptr> targetActors;
            if (!caster.isEmpty() && caster.getClass().isActor() && caster != MWMechanics::getPlayer())
                caster.getClass().getCreatureStats(caster).getAiSequence().getCombatTargets(targetActors);
            projectile->setValidTargets(targetActors);
        }
    }

    void ProjectileManager::processHits()
    {
        for (auto& projectileState : mProjectiles)
        {
            if (projectileState.mToDelete)
                continue;

            auto* projectile = mPhysics->getProjectile(projectileState.mPhysicsId);

            const auto pos = projectile->getSimulationPosition();
            projectileState.mNode->setPosition(pos);

            if (projectile->isActive())
                continue;

            const auto target = projectile->getTarget();
            auto caster = projectileState.getCaster();
            assert(target != caster);

            if (caster.isEmpty())
                caster = target;

            // Try to get a Ptr to the bow that was used. It might no longer exist.
            MWWorld::ManualRef projectileRef(*MWBase::Environment::get().getESMStore(), projectileState.mProjectileId);
            MWWorld::Ptr bow = projectileRef.getPtr();
            if (!caster.isEmpty() && projectileState.mProjectileId != projectileState.mBowId)
            {
                MWWorld::InventoryStore& inv = caster.getClass().getInventoryStore(caster);
                MWWorld::ContainerStoreIterator invIt = inv.getSlot(MWWorld::InventoryStore::Slot_CarriedRight);
                if (invIt != inv.end() && invIt->getCellRef().getRefId() == projectileState.mBowId)
                    bow = *invIt;
            }

            const auto hitPosition = Misc::Convert::toOsg(projectile->getHitPosition());

            if (projectile->getHitWater())
                mRendering->emitWaterRipple(hitPosition);

            MWMechanics::projectileHit(
                caster, target, bow, projectileRef.getPtr(), hitPosition, projectileState.mAttackStrength);
            projectileState.mToDelete = true;
        }

        for (auto& state : mLuaProjectiles)
        {
            if (state.mToDelete)
                continue;

            auto* projectile = mPhysics->getProjectile(state.mPhysicsId);
            const auto pos = projectile->getSimulationPosition();
            state.mNode->setPosition(pos);
            for (const auto& sound : state.mSounds)
                sound->setPosition(pos);

            if (projectile->isActive())
                continue;

            MWBase::Environment::get().getLuaManager()->projectileHit(state.mId, *projectile, state.mVelocity);

            state.mToDelete = true;
        }

        for (auto& projectileState : mProjectiles)
        {
            if (projectileState.mToDelete)
                cleanupProjectile(projectileState);
        }

        for (auto& state : mLuaProjectiles)
        {
            if (state.mToDelete)
                cleanupLuaProjectile(state);
        }
        mProjectiles.erase(std::remove_if(mProjectiles.begin(), mProjectiles.end(),
                               [](const State& state) { return state.mToDelete; }),
            mProjectiles.end());
        mLuaProjectiles.erase(std::remove_if(mLuaProjectiles.begin(), mLuaProjectiles.end(),
                                  [](const State& state) { return state.mToDelete; }),
            mLuaProjectiles.end());
    }

    void ProjectileManager::cleanupProjectile(ProjectileManager::ProjectileState& state)
    {
        mParent->removeChild(state.mNode);
        mPhysics->removeProjectile(state.mPhysicsId);
        state.mToDelete = true;
    }

    void ProjectileManager::cleanupMagicBolt(ProjectileManager::MagicBoltState& state)
    {
        mParent->removeChild(state.mNode);
        mPhysics->removeProjectile(state.mPhysicsId);
        state.mToDelete = true;
        for (size_t soundIter = 0; soundIter != state.mSounds.size(); soundIter++)
        {
            MWBase::Environment::get().getSoundManager()->stopSound(state.mSounds[soundIter]);
        }
    }

    void ProjectileManager::cleanupLuaProjectile(ProjectileManager::LuaProjectileState& state)
    {
        mParent->removeChild(state.mNode);
        mPhysics->removeProjectile(state.mPhysicsId);
        state.mToDelete = true;
        for (size_t soundIter = 0; soundIter != state.mSounds.size(); soundIter++)
        {
            MWBase::Environment::get().getSoundManager()->stopSound(state.mSounds[soundIter]);
        }
    }

    void ProjectileManager::clear()
    {
        for (auto& mProjectile : mProjectiles)
            cleanupProjectile(mProjectile);
        mProjectiles.clear();

        for (auto& luaProjectile : mLuaProjectiles)
            cleanupLuaProjectile(luaProjectile);
        mLuaProjectiles.clear();
    }

    void ProjectileManager::write(ESM::ESMWriter& writer, Loading::Listener& progress) const
    {
        for (const ProjectileState& projectile : mProjectiles)
        {
            writer.startRecord(ESM::REC_PROJ);

            ESM::ProjectileState state;
            state.mProjectileId = projectile.mProjectileId;
            state.mPosition = ESM::Vector3(osg::Vec3f(projectile.mNode->getPosition()));
            state.mOrientation = ESM::Quaternion(osg::Quat(projectile.mNode->getAttitude()));
            state.mCaster = projectile.mCaster;

            state.mBowId = projectile.mBowId;
            state.mVelocity = projectile.mVelocity;
            state.mAttackStrength = projectile.mAttackStrength;

            state.save(writer);

            writer.endRecord(ESM::REC_PROJ);
        }

        for (const LuaProjectileState& projectile : mLuaProjectiles)
        {
            writer.startRecord(ESM::REC_LPRJ);

            ESM::LuaProjectileState state;
            state.mModel = projectile.mModel;
            state.mPosition = ESM::Vector3(osg::Vec3f(projectile.mNode->getPosition()));
            state.mOrientation = ESM::Quaternion(osg::Quat(projectile.mNode->getAttitude()));
            state.mCaster = projectile.mCaster;

            state.mId = projectile.mId;
            state.mVelocity = projectile.mVelocity;
            state.mSoundIds = projectile.mSoundIds;
            state.mRemoveOnCasterDeath = projectile.mRemoveOnCasterDeath;
            state.mRadius = projectile.mRadius;
            state.mSpeed = projectile.mSpeed;
            state.mGravityMultiplier = projectile.mGravityMultiplier;
            state.mRotateSpeed = projectile.mRotateSpeed;
            state.mRotateAxis = projectile.mRotateAxis;
            state.mLightDiffuseColor = projectile.mLightDiffuseColor;
            state.mGlowColor = projectile.mGlowColor;
            state.mTexture = projectile.mTexture;

            state.save(writer);

            writer.endRecord(ESM::REC_LPRJ);
        }
    }

    bool ProjectileManager::readRecord(ESM::ESMReader& reader, uint32_t type)
    {
        if (type == ESM::REC_PROJ)
        {
            ESM::ProjectileState esm;
            esm.load(reader);

            ProjectileState state;
            state.mCaster = esm.mCaster;
            state.mBowId = esm.mBowId;
            state.mVelocity = esm.mVelocity;
            state.mProjectileId = esm.mProjectileId;
            state.mAttackStrength = esm.mAttackStrength;
            state.mToDelete = false;

            try
            {
                MWWorld::ManualRef ref(*MWBase::Environment::get().getESMStore(), esm.mProjectileId);
                MWWorld::Ptr ptr = ref.getPtr();
                std::optional<osg::Vec4> glow = std::nullopt;
                if (!ptr.getClass().getEnchantment(ptr).empty())
                    glow = ptr.getClass().getEnchantmentColor(ptr);

                VFS::Path::Normalized model = getModelPath(state.mProjectileId);
                createModel(state, model, osg::Vec3f(esm.mPosition), osg::Quat(esm.mOrientation), nullptr, std::nullopt,
                    std::nullopt);
                state.mPhysicsId = mPhysics->addProjectile(state.getCaster(), osg::Vec3f(esm.mPosition), model, 1.f);
            }
            catch (const std::exception& e)
            {
                Log(Debug::Warning) << "Failed to add projectile for " << esm.mProjectileId
                                    << " while reading projectile record: " << e.what();
                return true;
            }

            mProjectiles.push_back(state);
            return true;
        }
        if (type == ESM::REC_LPRJ)
        {
            ESM::LuaProjectileState esm;
            esm.load(reader);

            LuaProjectileState state;
            state.mModel = esm.mModel;
            state.mCaster = esm.mCaster;
            state.mToDelete = false;
            state.mId = esm.mId;
            state.mVelocity = esm.mVelocity;
            state.mSoundIds = esm.mSoundIds;
            state.mRemoveOnCasterDeath = esm.mRemoveOnCasterDeath;
            state.mRadius = esm.mRadius;
            state.mSpeed = esm.mSpeed;
            state.mGravityMultiplier = esm.mGravityMultiplier;
            state.mRotateSpeed = esm.mRotateSpeed;
            state.mRotateAxis = esm.mRotateAxis;
            state.mLightDiffuseColor = esm.mLightDiffuseColor;
            state.mGlowColor = esm.mGlowColor;
            state.mTexture = esm.mTexture;

            RotateCallback* rotate = nullptr;
            if (state.mRotateSpeed && state.mRotateAxis)
                rotate = new RotateCallback(state.mRotateAxis.value(), state.mRotateSpeed.value());

            try
            {
                createModel(state, state.mModel, osg::Vec3f(esm.mPosition), osg::Quat(esm.mOrientation), rotate,
                    state.mLightDiffuseColor, state.mGlowColor, state.mTexture);
            }
            catch (...)
            {
                return true;
            }

            MWBase::SoundManager* sndMgr = MWBase::Environment::get().getSoundManager();
            for (const auto& soundid : state.mSoundIds)
            {
                MWBase::Sound* sound = sndMgr->playSound3D(
                    osg::Vec3f(esm.mPosition), soundid, 1.0f, 1.0f, MWSound::Type::Sfx, MWSound::PlayMode::Loop);
                if (sound)
                    state.mSounds.push_back(sound);
            }

            state.mPhysicsId
                = mPhysics->addProjectile(state.getCaster(), osg::Vec3f(esm.mPosition), state.mModel, state.mRadius);
            mLuaProjectiles.push_back(std::move(state));
            return true;
        }
        if (type == ESM::REC_MPRJ)
        {
            // Dehardcoded into Lua, now implemented as a Lua Projectile (REC_LPRJ)
            // Not worth writing conversion code, as we will only be deleting projectiles that were
            // in flight at the moment of upgrading OpenMW version.
            reader.skipRecord();
            return true;
        }

        return false;
    }

    size_t ProjectileManager::countSavedGameRecords() const
    {
        return mLuaProjectiles.size() + mProjectiles.size();
    }

    void ProjectileManager::saveLoaded(const ESM::ESMReader& reader)
    {
        // Can't do this in readRecord because the vectors might get reallocated as they grow
        if (reader.mActorIdConverter)
        {
            for (ProjectileState& projectile : mProjectiles)
                reader.mActorIdConverter->convert(projectile.mCaster, projectile.mCaster.mIndex);
            for (LuaProjectileState& projectile : mLuaProjectiles)
                reader.mActorIdConverter->convert(projectile.mCaster, projectile.mCaster.mIndex);
        }
    }

    MWWorld::Ptr ProjectileManager::State::getCaster()
    {
        if (!mCasterHandle.isEmpty())
            return mCasterHandle;

        return MWBase::Environment::get().getWorldModel()->getPtr(mCaster);
    }

}
