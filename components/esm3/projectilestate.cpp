#include "projectilestate.hpp"

#include "esmreader.hpp"
#include "esmwriter.hpp"

namespace ESM
{

    void BaseProjectileState::save(ESMWriter& esm) const
    {
        esm.writeHNT("VEC3", mPosition);
        esm.writeHNT("QUAT", mOrientation);
        esm.writeFormId(mCaster, true, "ACTO");
    }

    void BaseProjectileState::load(ESMReader& esm)
    {
        esm.getHNT("VEC3", mPosition.mValues);
        esm.getHNT("QUAT", mOrientation.mValues);
        if (esm.getFormatVersion() <= MaxActorIdSaveGameFormatVersion)
        {
            mCaster.mIndex = static_cast<uint32_t>(-1);
            esm.getHNT(mCaster.mIndex, "ACTO");
        }
        else
            mCaster = esm.getFormId(true, "ACTO");
    }

    void MagicBoltState::save(ESMWriter& esm) const
    {
        // For compatibility, this ID must be written first
        esm.writeHNRefId("ID__", mProjectileId);
        BaseProjectileState::save(esm);

        esm.writeHNRefId("SPEL", mSpellId);
        esm.writeHNT("SPED", mSpeed);
        if (mItem.isSet())
            esm.writeFormId(mItem, true, "ITEM");
    }

    void MagicBoltState::load(ESMReader& esm)
    {
        // For compatibility, this ID must be read first
        mProjectileId = esm.getHNRefId("ID__");
        BaseProjectileState::load(esm);

        mSpellId = esm.getHNRefId("SPEL");
        esm.getHNT(mSpeed, "SPED");
        if (esm.peekNextSub("ITEM"))
            mItem = esm.getFormId(true, "ITEM");
        if (esm.isNextSub("SLOT")) // for backwards compatibility
            esm.skipHSub();
    }

    void ProjectileState::save(ESMWriter& esm) const
    {
        // For compatibility, this ID must be written first
        esm.writeHNRefId("ID__", mProjectileId);
        BaseProjectileState::save(esm);

        esm.writeHNRefId("BOW_", mBowId);
        esm.writeHNT("VEL_", mVelocity);
        esm.writeHNT("STR_", mAttackStrength);
    }

    void ProjectileState::load(ESMReader& esm)
    {
        // For compatibility, this ID must be read first
        mProjectileId = esm.getHNRefId("ID__");
        BaseProjectileState::load(esm);

        mBowId = esm.getHNRefId("BOW_");
        esm.getHNT("VEL_", mVelocity.mValues);

        mAttackStrength = 1.f;
        esm.getHNOT(mAttackStrength, "STR_");
    }

    void LuaProjectileState::save(ESMWriter& esm) const
    {
        BaseProjectileState::save(esm);

        esm.writeHNRefId("PID_", mId);
        esm.writeHNString("MODL", mModel);
        esm.writeHNT("VEL_", mVelocity);
        for (const auto& snd : mSoundIds)
            esm.writeHNRefId("SND_", snd);
        esm.writeHNT("REM_", mRemoveOnCasterDeath);

        auto writeOpt = [&esm]<typename T>(ESM::NAME name, const std::optional<T>& option) mutable {
            if (option)
                esm.writeHNT(name, option.value());
        };

        writeOpt("RADI", mRadius);
        writeOpt("SPD_", mSpeed);
        writeOpt("GRAV", mGravityMultiplier);
        writeOpt("RSPD", mRotateSpeed);
        writeOpt("AXIS", mRotateAxis);
        writeOpt("LGHT", mLightDiffuseColor);
        writeOpt("GLOW", mGlowColor);
        if (mTexture)
            esm.writeHNCString("TXTR", mTexture.value());
    }

    void LuaProjectileState::load(ESMReader& esm)
    {
        BaseProjectileState::load(esm);

        mId = esm.getHNRefId("PID_");
        mModel = esm.getHNString("MODL");
        esm.getHNT("VEL_", mVelocity.mValues);
        while (esm.peekNextSub("SND_"))
            mSoundIds.insert(esm.getHNRefId("SND_"));
        esm.getHNT("REM_", mRemoveOnCasterDeath);

        auto readOpt = [&esm]<typename T>(ESM::NAME name, std::optional<T>& option) mutable {
            T temp;
            if (esm.getHNOT(name, temp))
                option = temp;
        };
        auto readOptv = [&esm]<typename T>(ESM::NAME name, std::optional<T>& option) mutable {
            T temp;
            if (esm.getHNOT(name, temp._v))
                option = temp;
        };

        readOpt("RADI", mRadius);
        readOpt("SPD_", mSpeed);
        readOpt("GRAV", mGravityMultiplier);
        readOpt("RSPD", mRotateSpeed);
        readOptv("AXIS", mRotateAxis);
        readOptv("LGHT", mLightDiffuseColor);
        readOptv("GLOW", mGlowColor);
        auto txtr = esm.getHNOString("TXTR");
        if (txtr.length() > 0)
            mTexture = std::move(txtr);
    }
}
