#ifndef OPENMW_MWRENDER_SKY_H
#define OPENMW_MWRENDER_SKY_H

#include <string>
#include <memory>
#include <vector>

#include <osg/ref_ptr>
#include <osg/Vec4f>
#include <osg/Uniform>

namespace osg
{
    class Camera;
}

namespace osg
{
    class Group;
    class Node;
    class Material;
    class PositionAttitudeTransform;
}

namespace osgParticle
{
    class ParticleSystem;
}

namespace Resource
{
    class SceneManager;
}

namespace MWRender
{

    struct WeatherResult
    {
        std::string mCloudTexture;
        std::string mNextCloudTexture;
        float mCloudBlendFactor;

        osg::Vec4f mFogColor;

        osg::Vec4f mAmbientColor;

        osg::Vec4f mSkyColor;

        // sun light color
        osg::Vec4f mSunColor;

        // alpha is the sun transparency
        osg::Vec4f mSunDiscColor;

        float mFogDepth;

        float mDLFogFactor;
        float mDLFogOffset;

        float mWindSpeed;

        float mCloudSpeed;

        float mGlareView;

        bool mNight; // use night skybox
        float mNightFade; // fading factor for night skybox

        bool mIsStorm;

        std::string mAmbientLoopSoundID;
        float mAmbientSoundVolume;

        std::string mParticleEffect;
        std::string mRainEffect;
        float mEffectFade;

        float mRainSpeed;
        float mRainFrequency;
    };

    struct MoonState
    {
        enum Phase
        {
            Phase_Full = 0,
            Phase_WaningGibbous,
            Phase_ThirdQuarter,
            Phase_WaningCrescent,
            Phase_New,
            Phase_WaxingCrescent,
            Phase_FirstQuarter,
            Phase_WaxingGibbous,
            Phase_Unspecified
        };

        float mRotationFromHorizon;
        float mRotationFromNorth;
        Phase mPhase;
        float mShadowBlend;
        float mMoonAlpha;
    };

    ///@brief The SkyManager handles rendering of the sky domes, celestial bodies as well as other objects that need to be rendered
    /// relative to the camera (e.g. weather particle effects)
    class SkyManager
    {
    public:
        virtual ~SkyManager() {}

        virtual void update(float duration) = 0;

        virtual void setEnabled(bool enabled) = 0;

        virtual void setDate (int day, int month) = 0;
        ///< will be called even when sky is disabled.

        virtual int getMasserPhase() const = 0;
        ///< 0 new moon, 1 waxing or waning cresecent, 2 waxing or waning half,
        /// 3 waxing or waning gibbous, 4 full moon

        virtual int getSecundaPhase() const = 0;
        ///< 0 new moon, 1 waxing or waning cresecent, 2 waxing or waning half,
        /// 3 waxing or waning gibbous, 4 full moon

        virtual void setMoonColour (bool red) = 0;
        ///< change Secunda colour to red

        virtual void setWeather(const WeatherResult& weather) = 0;

        virtual void sunEnable() = 0;

        virtual void sunDisable() = 0;

        virtual bool isEnabled() = 0;

        virtual void setStormDirection(const osg::Vec3f& direction) = 0;

        virtual void setSunDirection(const osg::Vec3f& direction) = 0;

        virtual void setMasserState(const MoonState& state) = 0;
        virtual void setSecundaState(const MoonState& state) = 0;

        virtual void setGlareTimeOfDayFade(float val) = 0;

        /// Enable or disable the water plane (used to remove underwater weather particles)
        virtual void setWaterEnabled(bool enabled) = 0;

        /// Set height of water plane (used to remove underwater weather particles)
        virtual void setWaterHeight(float height) = 0;

        virtual void listAssetsToPreload(std::vector<std::string>& models, std::vector<std::string>& textures) = 0;

        virtual void setCamera(osg::Camera *camera) = 0;

        virtual void setRainIntensityUniform(osg::Uniform *uniform) = 0;

        virtual void setSunHeight(float) {}
        virtual void setWeather(int weatherID0, int weatherID1, float transitionFactor) {}
        virtual void setCameraPos(osg::Vec3f pos) {}
    };


    std::unique_ptr<SkyManager> createSkyManager(osg::Group* parentNode, Resource::SceneManager*);
}

#endif // GAME_RENDER_SKY_H
