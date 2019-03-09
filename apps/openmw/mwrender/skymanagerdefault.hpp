#ifndef OPENMW_MWRENDER_SKYMANAGERDEFAULT_H
#define OPENMW_MWRENDER_SKYMANAGERDEFAULT_H

#include "sky.hpp"

namespace MWRender
{
    class AtmosphereUpdater;
    class AtmosphereNightUpdater;
    class CloudUpdater;
    class Sun;
    class Moon;
    class RainShooter;
    class RainFader;
    class AlphaFader;
    class UnderwaterSwitchCallback;

    class SkyManagerDefault : public SkyManager
    {
    public:
        SkyManagerDefault(osg::Group* parentNode, Resource::SceneManager* sceneManager);
        ~SkyManagerDefault();

        void update(float duration) override;

        void setEnabled(bool enabled) override;

        void setDate (int day, int month) override;
        ///< will be called even when sky is disabled.

        int getMasserPhase() const override;
        ///< 0 new moon, 1 waxing or waning cresecent, 2 waxing or waning half,
        /// 3 waxing or waning gibbous, 4 full moon

        int getSecundaPhase() const override;
        ///< 0 new moon, 1 waxing or waning cresecent, 2 waxing or waning half,
        /// 3 waxing or waning gibbous, 4 full moon

        void setMoonColour (bool red) override;
        ///< change Secunda colour to red

        void setWeather(const WeatherResult& weather) override;

        void sunEnable() override;

        void sunDisable() override;

        bool isEnabled() override;

        void setStormDirection(const osg::Vec3f& direction) override;

        void setSunDirection(const osg::Vec3f& direction) override;

        void setMasserState(const MoonState& state) override;
        void setSecundaState(const MoonState& state) override;

        void setGlareTimeOfDayFade(float val) override;

        /// Enable or disable the water plane (used to remove underwater weather particles)
        void setWaterEnabled(bool enabled) override;

        /// Set height of water plane (used to remove underwater weather particles)
        void setWaterHeight(float height) override;

        void listAssetsToPreload(std::vector<std::string>& models, std::vector<std::string>& textures);

        void setCamera(osg::Camera *camera) override;

        void setRainIntensityUniform(osg::Uniform *uniform) override;

        bool hasRain();
        void setRainSpeed(float speed);

    private:
        void create();
        ///< no need to call this, automatically done on first enable()

        void createRain();
        void destroyRain();
        void switchUnderwaterRain();
        void updateRainParameters();

        Resource::SceneManager* mSceneManager;

        osg::Camera *mCamera;
        osg::Uniform *mRainIntensityUniform;

        osg::ref_ptr<osg::Group> mRootNode;
        osg::ref_ptr<osg::Group> mEarlyRenderBinRoot;

        osg::ref_ptr<osg::PositionAttitudeTransform> mParticleNode;
        osg::ref_ptr<osg::Node> mParticleEffect;
        std::vector<osg::ref_ptr<AlphaFader> > mParticleFaders;
        osg::ref_ptr<UnderwaterSwitchCallback> mUnderwaterSwitch;

        osg::ref_ptr<osg::PositionAttitudeTransform> mCloudNode;

        osg::ref_ptr<CloudUpdater> mCloudUpdater;
        osg::ref_ptr<CloudUpdater> mCloudUpdater2;
        osg::ref_ptr<osg::Node> mCloudMesh;
        osg::ref_ptr<osg::Node> mCloudMesh2;

        osg::ref_ptr<osg::Node> mAtmosphereDay;

        osg::ref_ptr<osg::PositionAttitudeTransform> mAtmosphereNightNode;
        float mAtmosphereNightRoll;
        osg::ref_ptr<AtmosphereNightUpdater> mAtmosphereNightUpdater;

        osg::ref_ptr<AtmosphereUpdater> mAtmosphereUpdater;

        std::unique_ptr<Sun> mSun;
        std::unique_ptr<Moon> mMasser;
        std::unique_ptr<Moon> mSecunda;

        osg::ref_ptr<osg::Group> mRainNode;
        osg::ref_ptr<osgParticle::ParticleSystem> mRainParticleSystem;
        osg::ref_ptr<RainShooter> mRainShooter;
        osg::ref_ptr<RainFader> mRainFader;

        bool mCreated;

        bool mIsStorm;

        int mDay;
        int mMonth;

        float mCloudAnimationTimer;

        float mRainTimer;

        osg::Vec3f mStormDirection;

        // remember some settings so we don't have to apply them again if they didn't change
        std::string mClouds;
        std::string mNextClouds;
        float mCloudBlendFactor;
        float mCloudSpeed;
        float mStarsOpacity;
        osg::Vec4f mCloudColour;
        osg::Vec4f mSkyColour;
        osg::Vec4f mFogColour;

        std::string mCurrentParticleEffect;

        float mRemainingTransitionTime;

        bool mRainEnabled;
        std::string mRainEffect;
        float mRainSpeed;
        float mRainFrequency;
        float mWindSpeed;

        bool mEnabled;
        bool mSunEnabled;

        float mWeatherAlpha;

        osg::Vec4f mMoonScriptColor;
    };
}

#endif
