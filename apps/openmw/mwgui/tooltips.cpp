#include "tooltips.hpp"

#include <format>

#include <MyGUI_Gui.h>
#include <MyGUI_ImageBox.h>
#include <MyGUI_InputManager.h>
#include <MyGUI_RenderManager.h>
#include <MyGUI_TextIterator.h>
#include <MyGUI_UString.h>

#include <components/esm/records.hpp>
#include <components/l10n/manager.hpp>
#include <components/misc/resourcehelpers.hpp>
#include <components/settings/values.hpp>
#include <components/widgets/box.hpp>

#include "../mwbase/environment.hpp"
#include "../mwbase/luamanager.hpp"
#include "../mwbase/mechanicsmanager.hpp"
#include "../mwbase/windowmanager.hpp"

#include "../mwmechanics/actorutil.hpp"
#include "../mwmechanics/spellutil.hpp"
#include "../mwworld/class.hpp"
#include "../mwworld/esmstore.hpp"

#include "inventorywindow.hpp"
#include "mapwindow.hpp"

#include "itemmodel.hpp"

namespace MWGui
{
    ToolTips::ToolTips()
        : Layout("openmw_tooltips.layout")
        , mFocusToolTipX(0.0)
        , mFocusToolTipY(0.0)
        , mHorizontalScrollIndex(0)
        , mRemainingDelay(Settings::gui().mTooltipDelay)
        , mLastMouseX(0)
        , mLastMouseY(0)
        , mEnabled(true)
        , mFullHelp(false)
        , mFrameDuration(0.f)
    {
        getWidget(mDynamicToolTipBox, "DynamicToolTipBox");

        mDynamicToolTipBox->setVisible(false);

        // turn off mouse focus so that getMouseFocusWidget returns the correct widget,
        // even if the mouse is over the tooltip
        mDynamicToolTipBox->setNeedMouseFocus(false);
        mMainWidget->setNeedMouseFocus(false);

        for (size_t i = 0; i < mMainWidget->getChildCount(); ++i)
        {
            mMainWidget->getChildAt(i)->setVisible(false);
        }
    }

    void ToolTips::setEnabled(bool enabled)
    {
        mEnabled = enabled;
    }

    void ToolTips::onFrame(float frameDuration)
    {
        mFrameDuration = frameDuration;
    }

    LuaTooltipInfo ToolTips::update(float frameDuration, const MWWorld::Ptr& worldFocus)
    {
        while (mDynamicToolTipBox->getChildCount())
        {
            MyGUI::Gui::getInstance().destroyWidget(mDynamicToolTipBox->getChildAt(0));
        }

        // start by hiding everything
        for (size_t i = 0; i < mMainWidget->getChildCount(); ++i)
        {
            mMainWidget->getChildAt(i)->setVisible(false);
        }

        const MyGUI::IntSize& viewSize = MyGUI::RenderManager::getInstance().getViewSize();

        if (!mEnabled)
        {
            return LuaTooltipInfo();
        }

        MWBase::WindowManager* winMgr = MWBase::Environment::get().getWindowManager();
        bool guiMode = winMgr->isGuiMode();

        if (guiMode)
        {
            if (!winMgr->getCursorVisible() && !winMgr->getControllerTooltipVisible())
                return LuaTooltipInfo();
            const MyGUI::IntPoint& mousePos = MyGUI::InputManager::getInstance().getMousePosition();

            if (winMgr->getWorldMouseOver()
                && (winMgr->isConsoleMode() || (winMgr->getMode() == GM_Container)
                    || (winMgr->getMode() == GM_Inventory)))
            {
                if (worldFocus.isEmpty())
                    return LuaTooltipInfo();

                return worldFocus;
            }

            else
            {
                if (mousePos.left == mLastMouseX && mousePos.top == mLastMouseY)
                {
                    mRemainingDelay -= frameDuration;
                }
                else
                {
                    mHorizontalScrollIndex = 0;
                    mRemainingDelay = Settings::gui().mTooltipDelay;
                }
                mLastMouseX = mousePos.left;
                mLastMouseY = mousePos.top;

                if (mRemainingDelay > 0)
                    return LuaTooltipInfo();

                MyGUI::Widget* focus = MyGUI::InputManager::getInstance().getMouseFocusWidget();
                if (focus == nullptr)
                    return LuaTooltipInfo();

                MyGUI::IntSize tooltipSize;

                // try to go 1 level up until there is a widget that has tooltip
                // this is necessary because some skin elements are actually separate widgets
                while (!focus->isUserString("ToolTipType"))
                {
                    focus = focus->getParent();
                    if (!focus)
                    {
                        return LuaTooltipInfo();
                    }
                }

                std::string_view typeStr = focus->getUserString("ToolTipType");

                if (typeStr.empty())
                {
                    return LuaTooltipInfo();
                }

                if (auto type = LuaTooltipInfo::fromString(typeStr); type != LuaTooltipInfo::Type::None)
                {
                    std::string_view key = focus->getUserString("ToolTipKey");
                    std::string_view caption = focus->getUserString("ToolTipCaption");
                    LuaTooltipInfo info;
                    info.mType = type;
                    if (!key.empty())
                        info.mKey = key;
                    if (!caption.empty())
                        info.mCaption = caption;
                    info.mSimplified = focus->getUserString("ToolTipSimplified") == "true";
                    switch (type)
                    {
                        case LuaTooltipInfo::Type::MapMarker:
                        {
                            LocalMapBase::MarkerUserData data = *focus->getUserData<LocalMapBase::MarkerUserData>();

                            if (!data.isPositionExplored())
                                return LuaTooltipInfo();

                            info.mNotes = std::move(data.notes);
                        }
                        break;
                        case LuaTooltipInfo::Type::Object:
                        {
                            auto focusObject = *focus->getUserData<MWWorld::Ptr>();
                            if (focusObject.isEmpty())
                                return LuaTooltipInfo();
                            info.mObject = focusObject;
                        }
                        break;
                        default:
                            break;
                    }
                    return info;
                }
                else if (typeStr == "ItemModelIndex")
                {
                    std::pair<ItemModel::ModelIndex, ItemModel*> pair
                        = *focus->getUserData<std::pair<ItemModel::ModelIndex, ItemModel*>>();
                    auto focusObject = pair.second->getItem(pair.first).mBase;
                    if (focusObject.isEmpty())
                        return LuaTooltipInfo();
                    return focusObject;
                }
                else if (typeStr == "AvatarItemSelection")
                {
                    MyGUI::IntCoord avatarPos = focus->getAbsoluteCoord();
                    MyGUI::IntPoint relMousePos = MyGUI::InputManager::getInstance().getMousePosition()
                        - MyGUI::IntPoint(avatarPos.left, avatarPos.top);
                    MWWorld::Ptr focusObject
                        = winMgr->getInventoryWindow()->getAvatarSelectedItem(relMousePos.left, relMousePos.top);

                    if (focusObject.isEmpty())
                        return LuaTooltipInfo();
                    return focusObject;
                }
                else if (typeStr == "Layout")
                {
                    LuaTooltipInfo info;
                    auto layout = focus->getUserString("ToolTipLayout");
                    if (layout == "TextToolTip")
                        info.mType = LuaTooltipInfo::Type::Caption;
                    if (layout == "TextToolTipOneLine")
                        info.mType = LuaTooltipInfo::Type::CaptionOneLine;
                    std::string_view caption = focus->getUserString("Caption_Text");
                    if (caption.size() > 3)
                    {
                        // Remove #{} wrappers
                        caption.remove_prefix(2);
                        caption.remove_suffix(1);
                        if (auto pos = caption.find(":"); pos != std::string::npos)
                        {
                            std::string_view context = caption.substr(0, pos);
                            std::string_view key = caption.substr(pos + 1);
                            info.mCaption = MWBase::Environment::get().getL10nManager()->getMessage(context, key);
                        }
                        else
                        {
                            auto result
                                = MWBase::Environment::get().getESMStore()->get<ESM::GameSetting>().search(caption);
                            if (result && result->mValue.getType() == ESM::VT_String)
                                info.mCaption = result->mValue.getString();
                        }
                    }

                    return info;
                }
                else
                    throw std::runtime_error("unknown tooltip type");

                MyGUI::IntPoint tooltipPosition = MyGUI::InputManager::getInstance().getMousePosition();

                position(tooltipPosition, tooltipSize, viewSize);

                setCoord(tooltipPosition.left, tooltipPosition.top, tooltipSize.width, tooltipSize.height);
                return LuaTooltipInfo();
            }
        }
        if (worldFocus.isEmpty())
            return LuaTooltipInfo();
        return worldFocus;
    }

    void ToolTips::position(MyGUI::IntPoint& position, MyGUI::IntSize size, MyGUI::IntSize viewportSize)
    {
        position += MyGUI::IntPoint(0, 32)
            - MyGUI::IntPoint(static_cast<int>(MyGUI::InputManager::getInstance().getMousePosition().left
                                  / float(viewportSize.width) * size.width),
                0);

        if ((position.left + size.width) > viewportSize.width)
        {
            position.left = viewportSize.width - size.width;
        }
        if ((position.top + size.height) > viewportSize.height)
        {
            position.top = MyGUI::InputManager::getInstance().getMousePosition().top - size.height - 8;
        }
    }

    void ToolTips::clear()
    {
        // This function is only called during state cleanup, so there's no need to send
        // a lua engine handler for this assignment.
        mLuaTooltipInfo = MWWorld::Ptr();

        while (mDynamicToolTipBox->getChildCount())
        {
            MyGUI::Gui::getInstance().destroyWidget(mDynamicToolTipBox->getChildAt(0));
        }

        for (size_t i = 0; i < mMainWidget->getChildCount(); ++i)
        {
            mMainWidget->getChildAt(i)->setVisible(false);
        }
    }

    void ToolTips::setFocusObject(const MWWorld::Ptr& worldFocus)
    {
        auto info = update(mFrameDuration, worldFocus);

        if (info != mLuaTooltipInfo)
        {
            mLuaTooltipInfo = info;
            MWBase::Environment::get().getLuaManager()->setTooltipInfo(info);
        }
    }

    bool ToolTips::checkOwned()
    {
        if (!mLuaTooltipInfo.mObject || mLuaTooltipInfo.mObject->isEmpty())
            return false;

        MWWorld::Ptr ptr = MWMechanics::getPlayer();
        MWWorld::Ptr victim;

        MWBase::MechanicsManager* mm = MWBase::Environment::get().getMechanicsManager();
        return !mm->isAllowedToUse(ptr, mLuaTooltipInfo.mObject.value(), victim);
    }

    std::string ToolTips::toString(const float value)
    {
        std::string s = std::format("{:.2f}", value);
        // Trim result so 1.00 turns into 1
        while (!s.empty() && s.back() == '0')
            s.pop_back();
        if (!s.empty() && s.back() == '.')
            s.pop_back();
        return s;
    }

    std::string ToolTips::toString(const int value)
    {
        return std::to_string(value);
    }

    std::string ToolTips::getWeightString(const float weight, std::string_view prefix)
    {
        if (weight == 0)
            return {};
        return std::format("\n{}: {}", prefix, toString(weight));
    }

    std::string ToolTips::getPercentString(const float value, std::string_view prefix)
    {
        if (value == 0)
            return {};
        return std::format("\n{}: {}%", prefix, toString(value * 100));
    }

    std::string ToolTips::getValueString(const int value, std::string_view prefix)
    {
        if (value == 0)
            return {};
        return std::format("\n{}: {}", prefix, value);
    }

    std::string ToolTips::getMiscString(std::string_view text, std::string_view prefix)
    {
        if (text.empty())
            return {};
        return std::format("\n{}: {}", prefix, text);
    }

    std::string ToolTips::getCountString(const int value)
    {
        if (value == 1)
            return {};
        return std::format(" ({})", value);
    }

    std::string ToolTips::getSoulString(const MWWorld::CellRef& cellref)
    {
        const ESM::RefId& soul = cellref.getSoul();
        if (soul.empty())
            return {};
        const MWWorld::ESMStore& store = *MWBase::Environment::get().getESMStore();
        const ESM::Creature* creature = store.get<ESM::Creature>().search(soul);
        if (!creature)
            return {};
        if (creature->mName.empty())
            return std::format(" ({})", creature->mId.toDebugString());
        return std::format(" ({})", creature->mName);
    }

    std::string ToolTips::getCellRefString(const MWWorld::CellRef& cellref)
    {
        std::string ret;
        ret += getMiscString(cellref.getOwner().getRefIdString(), "Owner");
        const ESM::RefId& factionId = cellref.getFaction();
        if (!factionId.empty())
        {
            const MWWorld::ESMStore& store = *MWBase::Environment::get().getESMStore();
            const ESM::Faction* fact = store.get<ESM::Faction>().search(factionId);
            if (fact != nullptr)
            {
                ret += getMiscString(fact->mName.empty() ? factionId.getRefIdString() : fact->mName, "Owner Faction");
                if (cellref.getFactionRank() >= 0)
                {
                    int rank = cellref.getFactionRank();
                    const std::string& rankName = fact->mRanks[rank];
                    if (rankName.empty())
                        ret += getValueString(cellref.getFactionRank(), "Rank");
                    else
                        ret += getMiscString(rankName, "Rank");
                }
            }
        }

        std::vector<std::pair<ESM::RefId, int>> itemOwners
            = MWBase::Environment::get().getMechanicsManager()->getStolenItemOwners(cellref.getRefId());

        for (std::pair<ESM::RefId, int>& owner : itemOwners)
        {
            if (owner.second == std::numeric_limits<int>::max())
                ret += std::format("\nStolen from {}", owner.first.toDebugString()); // for legacy (ESS) savegames
            else
                ret += std::format("\nStolen {} from {}", owner.second, owner.first.toDebugString());
        }

        ret += getMiscString(cellref.getGlobalVariable(), "Global");
        return ret;
    }

    std::string ToolTips::getDurationString(float duration, std::string_view prefix)
    {
        auto l10n = MWBase::Environment::get().getL10nManager()->getContext("Interface");

        std::string ret(prefix);
        ret += ": ";

        if (duration < 1.f)
        {
            ret += l10n->formatMessage("DurationSecond", { "seconds" }, { 0 });
            return ret;
        }

        constexpr int secondsPerMinute = 60; // 60 seconds
        constexpr int secondsPerHour = secondsPerMinute * 60; // 60 minutes
        constexpr int secondsPerDay = secondsPerHour * 24; // 24 hours
        constexpr int secondsPerMonth = secondsPerDay * 30; // 30 days
        constexpr int secondsPerYear = secondsPerDay * 365;
        int fullDuration = static_cast<int>(duration);
        int units = 0;
        int years = fullDuration / secondsPerYear;
        int months = fullDuration % secondsPerYear / secondsPerMonth;
        int days = fullDuration % secondsPerYear % secondsPerMonth
            / secondsPerDay; // Because a year is not exactly 12 "months"
        int hours = fullDuration % secondsPerDay / secondsPerHour;
        int minutes = fullDuration % secondsPerHour / secondsPerMinute;
        int seconds = fullDuration % secondsPerMinute;
        if (years)
        {
            units++;
            ret += l10n->formatMessage("DurationYear", { "years" }, { years });
        }
        if (months)
        {
            units++;
            ret += l10n->formatMessage("DurationMonth", { "months" }, { months });
        }
        if (units < 2 && days)
        {
            units++;
            ret += l10n->formatMessage("DurationDay", { "days" }, { days });
        }
        if (units < 2 && hours)
        {
            units++;
            ret += l10n->formatMessage("DurationHour", { "hours" }, { hours });
        }
        if (units >= 2)
            return ret;
        if (minutes)
            ret += l10n->formatMessage("DurationMinute", { "minutes" }, { minutes });
        if (seconds)
            ret += l10n->formatMessage("DurationSecond", { "seconds" }, { seconds });

        return ret;
    }

    bool ToolTips::toggleFullHelp()
    {
        mFullHelp = !mFullHelp;
        return mFullHelp;
    }

    bool ToolTips::getFullHelp() const
    {
        return mFullHelp;
    }

    void ToolTips::setFocusObjectScreenCoords(float x, float y)
    {
        mFocusToolTipX = x;
        mFocusToolTipY = y;
    }

    void ToolTips::createSkillToolTip(MyGUI::Widget* widget, ESM::RefId skillId)
    {
        if (skillId.empty())
            return;

        widget->setUserString("ToolTipType", "Skill");
        widget->setUserString("ToolTipKey", skillId.serializeText());
        widget->setUserString("ToolTipSimplified", "true");
    }

    void ToolTips::createAttributeToolTip(MyGUI::Widget* widget, ESM::RefId attributeId)
    {
        const ESM::Attribute* attribute
            = MWBase::Environment::get().getESMStore()->get<ESM::Attribute>().search(attributeId);
        if (!attribute)
            return;

        widget->setUserString("ToolTipType", "Attribute");
        widget->setUserString("ToolTipKey", attribute->mId.toString());
    }

    void ToolTips::createSpecializationToolTip(MyGUI::Widget* widget, std::string_view name, int specId)
    {
        std::string key = "";
        switch (static_cast<ESM::Class::Specialization>(specId))
        {

            case ESM::Class::Combat:
                key = "combat";
                break;
            case ESM::Class::Magic:
                key = "magic";
                break;
            case ESM::Class::Stealth:
                key = "stealth";
                break;
        }

        widget->setUserString("ToolTipType", "Specialization");
        widget->setUserString("ToolTipKey", key);
    }

    void ToolTips::createBirthsignToolTip(MyGUI::Widget* widget, const ESM::RefId& birthsignId)
    {
        widget->setUserString("ToolTipType", "BirthSign");
        widget->setUserString("ToolTipKey", birthsignId.serializeText());
    }

    void ToolTips::createRaceToolTip(MyGUI::Widget* widget, const ESM::Race* playerRace)
    {
        widget->setUserString("ToolTipType", "Race");
        widget->setUserString("ToolTipKey", playerRace->mId.serializeText());
    }

    void ToolTips::createClassToolTip(MyGUI::Widget* widget, const ESM::Class& playerClass)
    {
        if (playerClass.mName.empty())
            return;

        widget->setUserString("ToolTipType", "Class");
        widget->setUserString("ToolTipKey", playerClass.mId.serializeText());
    }

    void ToolTips::createMagicEffectToolTip(MyGUI::Widget* widget, ESM::RefId effectId)
    {
        widget->setUserString("ToolTipType", "MagicEffect");
        widget->setUserString("ToolTipKey", effectId.serializeText());
    }

    std::string_view LuaTooltipInfo::toString(Type type)
    {
        switch (type)
        {
            case Type::Object:
                return "Object";
            case Type::Spell:
                return "Spell";
            case Type::MagicEffect:
                return "MagicEffect";
            case Type::Attribute:
                return "Attribute";
            case Type::Skill:
                return "Skill";
            case Type::Faction:
                return "Faction";
            case Type::HandToHand:
                return "HandToHand";
            case Type::Level:
                return "Level";
            case Type::Stat:
                return "Stat";
            case Type::Specialization:
                return "Specialization";
            case Type::ActiveSpellEffect:
                return "ActiveSpellEffect";
            case Type::MapMarker:
                return "MapMarker";
            case Type::Race:
                return "Race";
            case Type::Class:
                return "Class";
            case Type::BirthSign:
                return "BirthSign";
            case Type::Caption:
                return "Caption";
            case Type::CaptionOneLine:
                return "CaptionOneLine";
            default:
                return "None";
                break;
        }
    }

    LuaTooltipInfo::Type LuaTooltipInfo::fromString(std::string_view type)
    {
        if (type == "Object")
            return Type::Object;
        else if (type == "Spell")
            return Type::Spell;
        else if (type == "MagicEffect")
            return Type::MagicEffect;
        else if (type == "Attribute")
            return Type::Attribute;
        else if (type == "Skill")
            return Type::Skill;
        else if (type == "Faction")
            return Type::Faction;
        else if (type == "Level")
            return Type::Level;
        else if (type == "HandToHand")
            return Type::HandToHand;
        else if (type == "Stat")
            return Type::Stat;
        else if (type == "Specialization")
            return Type::Specialization;
        else if (type == "ActiveSpellEffect")
            return Type::ActiveSpellEffect;
        else if (type == "MapMarker")
            return Type::MapMarker;
        else if (type == "BirthSign")
            return Type::BirthSign;
        else if (type == "Class")
            return Type::Class;
        else if (type == "Race")
            return Type::Race;
        else if (type == "Caption")
            return Type::Caption;
        else if (type == "CaptionOneLine")
            return Type::CaptionOneLine;
        return Type::None;
    }
}
