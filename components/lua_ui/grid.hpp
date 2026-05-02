#ifndef OPENMW_LUAUI_GRID
#define OPENMW_LUAUI_GRID

#include "alignment.hpp"
#include "widget.hpp"

namespace LuaUi
{
    class LuaGrid : public MyGUI::Widget, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaGrid);

        struct GridTrackDefinition
        {
            int mSize = 0;
            float mRelativeSize = 0.f;
        };

        struct GridChildPlacement
        {
            WidgetExtension* mWidget = nullptr;
            int mResolvedColumn = 0;
            int mResolvedRow = 0;
            int mColumnSpan = 1;
            int mRowSpan = 1;
            bool mHasExplicitColumn = false;
            bool mHasExplicitRow = false;
        };

    protected:
        void initialize() override;

        void updateTemplate() override;
        void updateProperties() override;
        void updateChildren() override;
        void updateCoord() override;
        const std::vector<std::string_view>& allUsedProperties() const override;

    private:
        // Parses a grid template property table into internal track definitions
        std::vector<GridTrackDefinition> parseTrackTemplate(std::string_view propertyName);
        // Parses one template track object ({ size, relativeSize }) into a normalized track definition
        static GridTrackDefinition parseTrackDefinition(
            const sol::object& value, std::string_view propertyName, std::size_t index);

        // Reads and normalizes one child's external grid placement and span settings
        static GridChildPlacement readChildPlacement(WidgetExtension* child, std::size_t index);

        int mGap = 0;
        int mRowGap = 0;
        int mColumnGap = 0;
        Alignment mHorizontalAlign = Alignment::Start;
        Alignment mVerticalAlign = Alignment::Start;
        std::vector<GridTrackDefinition> mTemplateColumns;
        std::vector<GridTrackDefinition> mTemplateRows;
    };
}

#endif // OPENMW_LUAUI_GRID
