#ifndef OPENMW_LUAUI_GRID
#define OPENMW_LUAUI_GRID

#include "widget.hpp"

namespace LuaUi
{
    class LuaGrid : public MyGUI::Widget, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaGrid);

        struct GridTrackDefinition
        {
            int mPixels = 0;
            int mFr = 0;
            bool mIsFraction = false;
        };

    protected:
        void initialize() override;

        void updateTemplate() override;
        void updateProperties() override;
        void updateChildren() override;
        const std::vector<std::string_view>& allUsedProperties() const override;

    private:
        std::vector<GridTrackDefinition> parseTrackTemplate(std::string_view propertyName);
        static GridTrackDefinition parseTrackDefinition(
            const sol::object& value, std::string_view propertyName, std::size_t index);

        int mGap = 0;
        int mRowGap = 0;
        int mColumnGap = 0;
        std::vector<GridTrackDefinition> mTemplateColumns;
        std::vector<GridTrackDefinition> mTemplateRows;
    };
}

#endif // OPENMW_LUAUI_GRID
