#ifndef MWGUI_TOOLTIPS_H
#define MWGUI_TOOLTIPS_H

#include "../mwworld/ptr.hpp"
#include "layout.hpp"

#include "widgets.hpp"

namespace ESM
{
    struct Class;
    struct Race;
}

namespace MWGui
{
    struct LuaTooltipInfo
    {
        enum class Type
        {
            ActiveSpellEffect,
            Attribute,
            BirthSign,
            Caption,
            CaptionOneLine,
            Class,
            Faction,
            HandToHand,
            Level,
            MagicEffect,
            MapMarker,
            None,
            Object,
            Race,
            Skill,
            Specialization,
            Spell,
            Stat,
        };
        static std::string_view toString(Type type);
        static Type fromString(std::string_view type);

        LuaTooltipInfo() = default;
        LuaTooltipInfo(MWWorld::Ptr object)
            : mType(Type::Object)
            , mObject(object)
        {
        }

        LuaTooltipInfo(std::string str)
            : mType(Type::Caption)
            , mCaption(str)
        {
        }

        Type mType = Type::None;
        bool mSimplified = false;
        std::optional<MWWorld::Ptr> mObject;
        std::optional<std::string> mCaption;
        std::optional<std::string> mKey;
        std::vector<std::string> mNotes;

        bool operator==(const LuaTooltipInfo& rhs) const = default;
    };

    // Info about tooltip that is supplied by the MWWorld::Class object
    struct ToolTipInfo
    {
    public:
        ToolTipInfo()
            : imageSize(32)
            , remainingEnchantCharge(-1)
            , isPotion(false)
            , isIngredient(false)
            , wordWrap(true)
        {
        }

        std::string caption;
        std::string text;
        std::string extra;
        std::string icon;
        int imageSize;

        // enchantment (for cloth, armor, weapons)
        ESM::RefId enchant;
        int remainingEnchantCharge;

        // effects (for potions, ingredients)
        Widgets::SpellEffectList effects;

        // local map notes
        std::vector<std::string> notes;

        bool isPotion; // potions do not show target in the tooltip
        bool isIngredient; // ingredients have no effect magnitude
        bool wordWrap;
    };

    class ToolTips : public Layout
    {
    public:
        ToolTips();

        void onFrame(float frameDuration);
        LuaTooltipInfo update(float frameDuration, const MWWorld::Ptr& worldFocus);

        void setEnabled(bool enabled);

        bool toggleFullHelp(); ///< show extra info in item tooltips (owner, script)
        bool getFullHelp() const;

        void clear();

        void setFocusObject(const MWWorld::Ptr& focus);
        void setFocusObjectScreenCoords(float x, float y);
        ///< set the screen-space position of the tooltip for focused object

        static std::string getWeightString(const float weight, std::string_view prefix);
        static std::string getPercentString(const float value, std::string_view prefix);
        static std::string getValueString(const int value, std::string_view prefix);
        ///< @return "prefix: value" or "" if value is 0

        static std::string getMiscString(std::string_view text, std::string_view prefix);
        ///< @return "prefix: text" or "" if text is empty

        static std::string toString(const float value);
        static std::string toString(const int value);

        static std::string getCountString(const int value);
        ///< @return blank string if count is 1, or else " (value)"

        static std::string getSoulString(const MWWorld::CellRef& cellref);
        ///< Returns a string containing the name of the creature that the ID in the cellref's soul field belongs to.

        static std::string getCellRefString(const MWWorld::CellRef& cellref);
        ///< Returns a string containing debug tooltip information about the given cellref.

        static std::string getDurationString(float duration, std::string_view prefix);
        ///< Returns duration as two largest time units, rounded down. Note: not localized; no line break.

        // these do not create an actual tooltip, but they fill in the data that is required so the tooltip
        // system knows what to show in case this widget is hovered
        static void createSkillToolTip(MyGUI::Widget* widget, ESM::RefId skillId);
        static void createAttributeToolTip(MyGUI::Widget* widget, ESM::RefId attributeId);
        static void createSpecializationToolTip(MyGUI::Widget* widget, std::string_view name, int specId);
        static void createBirthsignToolTip(MyGUI::Widget* widget, const ESM::RefId& birthsignId);
        static void createRaceToolTip(MyGUI::Widget* widget, const ESM::Race* playerRace);
        static void createClassToolTip(MyGUI::Widget* widget, const ESM::Class& playerClass);
        static void createMagicEffectToolTip(MyGUI::Widget* widget, ESM::RefId effectId);

        bool checkOwned();
        /// Returns True if taking mFocusObject would be crime

    private:
        MyGUI::Widget* mDynamicToolTipBox;

        LuaTooltipInfo mLuaTooltipInfo;

        MyGUI::IntSize createToolTip(const ToolTipInfo& info, bool isOwned = false);
        ///< @return requested tooltip size
        /// @param isFocusObject Is the object this tooltips originates from mFocusObject?

        float mFocusToolTipX;
        float mFocusToolTipY;

        /// Adjust position for a tooltip so that it doesn't leave the screen and does not obscure the mouse cursor
        void position(MyGUI::IntPoint& position, MyGUI::IntSize size, MyGUI::IntSize viewportSize);

        int mHorizontalScrollIndex;

        float mRemainingDelay; // remaining time until tooltip will show

        int mLastMouseX;
        int mLastMouseY;

        bool mEnabled;

        bool mFullHelp;

        float mFrameDuration;
    };
}
#endif
