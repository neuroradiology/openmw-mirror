#include "regionbindings.hpp"
#include "recordstore.hpp"

#include <algorithm>
#include <optional>
#include <vector>

#include <components/esm3/loadregn.hpp>
#include <components/esm3/loadsoun.hpp>
#include <components/lua/luastate.hpp>
#include <components/misc/color.hpp>

#include "../mwworld/weather.hpp"

namespace
{
    struct RegionWeatherProbabilitiesProxy
    {
        ESM::RefId mRegionId;

        const ESM::Region& findRegion() const
        {
            return *MWBase::Environment::get().getESMStore()->get<ESM::Region>().find(mRegionId);
        }

        std::optional<size_t> getWeatherIndex(std::string_view weatherId) const
        {
            const MWWorld::Weather* weather
                = MWBase::Environment::get().getWorld()->getWeather(ESM::RefId::deserializeText(weatherId));
            if (weather == nullptr)
                return std::nullopt;
            return static_cast<size_t>(weather->mScriptId);
        }

        std::optional<uint8_t> get(std::string_view weatherId) const
        {
            std::optional<size_t> weatherIndex = getWeatherIndex(weatherId);
            if (!weatherIndex.has_value())
                return std::nullopt;
            return findRegion().mData.mProbabilities[*weatherIndex];
        }

        void set(std::string_view weatherId, unsigned value)
        {
            if (value > 100)
                throw std::runtime_error("Weather probability must be between 0 and 100");

            std::optional<size_t> weatherIndex = getWeatherIndex(weatherId);
            if (!weatherIndex.has_value())
                throw std::runtime_error("Unknown weather id: " + std::string(weatherId));

            auto* region = const_cast<ESM::Region*>(
                MWBase::Environment::get().getESMStore()->get<ESM::Region>().search(mRegionId));
            if (region == nullptr)
                throw std::runtime_error("Unknown region id: " + mRegionId.serializeText());

            std::vector<uint8_t> chances(region->mData.mProbabilities.begin(), region->mData.mProbabilities.end());
            chances[*weatherIndex] = static_cast<uint8_t>(value);
            std::copy(chances.begin(), chances.end(), region->mData.mProbabilities.begin());
            MWBase::Environment::get().getWorld()->modRegion(mRegionId, chances);
        }
    };
}

namespace sol
{
    template <>
    struct is_automagical<ESM::Region> : std::false_type
    {
    };
    template <>
    struct is_automagical<ESM::Region::SoundRef> : std::false_type
    {
    };
    template <>
    struct is_automagical<RegionWeatherProbabilitiesProxy> : std::false_type
    {
    };
}

namespace MWLua
{
    sol::table initCoreRegionBindings(const Context& context)
    {
        sol::state_view lua = context.sol();
        sol::table regions(lua, sol::create);
        addRecordFunctionBinding<ESM::Region>(regions, context);
        auto soundRefT = lua.new_usertype<ESM::Region::SoundRef>("ESM3_RegionSoundRef");

        soundRefT[sol::meta_function::to_string] = [](const ESM::Region::SoundRef& ref) -> std::string {
            return "ESM3_RegionSoundRef[" + ref.mSound.toDebugString() + "]";
        };
        soundRefT["soundId"]
            = sol::readonly_property([](const ESM::Region::SoundRef& ref) { return ref.mSound.serializeText(); });

        soundRefT["chance"] = sol::readonly_property([](const ESM::Region::SoundRef& ref) { return ref.mChance; });

        // Region record
        auto regionT = lua.new_usertype<ESM::Region>("ESM3_Region");
        auto weatherProbabilitiesT
            = lua.new_usertype<RegionWeatherProbabilitiesProxy>("ESM3_RegionWeatherProbabilities");
        regionT[sol::meta_function::to_string]
            = [](const ESM::Region& rec) -> std::string { return "ESM3_Region[" + rec.mId.toDebugString() + "]"; };
        regionT["id"] = sol::readonly_property([](const ESM::Region& rec) { return rec.mId.serializeText(); });
        regionT["name"] = sol::readonly_property([](const ESM::Region& rec) -> std::string_view { return rec.mName; });
        regionT["mapColor"] = sol::readonly_property(
            [](const ESM::Region& rec) -> Misc::Color { return Misc::Color::fromRGB(rec.mMapColor); });
        regionT["sleepList"]
            = sol::readonly_property([](const ESM::Region& rec) -> ESM::RefId { return rec.mSleepList; });

        weatherProbabilitiesT[sol::meta_function::to_string]
            = [](const RegionWeatherProbabilitiesProxy& probabilities) {
                  return "ESM3_RegionWeatherProbabilities[" + probabilities.mRegionId.serializeText() + "]";
              };
        weatherProbabilitiesT[sol::meta_function::length] = [](const RegionWeatherProbabilitiesProxy& probabilities) {
            return probabilities.findRegion().mData.mProbabilities.size();
        };
        weatherProbabilitiesT[sol::meta_function::index]
            = [](const RegionWeatherProbabilitiesProxy& probabilities, std::string_view weatherId) {
                  return probabilities.get(weatherId);
              };
        weatherProbabilitiesT[sol::meta_function::new_index]
            = [](RegionWeatherProbabilitiesProxy& probabilities, std::string_view weatherId, unsigned value) {
                  probabilities.set(weatherId, value);
              };
        weatherProbabilitiesT[sol::meta_function::pairs] = [](sol::this_state ts,
                                                               const RegionWeatherProbabilitiesProxy& probabilities) {
            sol::state_view lua(ts);
            size_t index = 0;
            const auto& weathers = MWBase::Environment::get().getWorld()->getAllWeather();
            return sol::as_function(
                [lua, index, &weathers, probabilities]() mutable -> std::pair<sol::object, sol::object> {
                    if (index >= weathers.size())
                        return { sol::make_object(lua, sol::lua_nil), sol::make_object(lua, sol::lua_nil) };

                    const MWWorld::Weather& weather = weathers[index++];
                    return { sol::make_object(lua, weather.mId.serializeText()),
                        sol::make_object(lua, probabilities.findRegion().mData.mProbabilities[weather.mScriptId]) };
                });
        };

        regionT["weatherProbabilities"]
            = sol::readonly_property([](const ESM::Region& rec) { return RegionWeatherProbabilitiesProxy{ rec.mId }; });
        regionT["sounds"] = sol::readonly_property([lua = lua.lua_state()](const ESM::Region& rec) {
            sol::table res(lua, sol::create);
            for (const auto& soundRef : rec.mSoundList)
                res.add(soundRef);
            return LuaUtil::makeReadOnly(res);
        });
        return LuaUtil::makeReadOnly(regions);
    }
}
