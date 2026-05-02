#ifndef OPENMW_LUAUI_GRID
#define OPENMW_LUAUI_GRID

#include "widget.hpp"

namespace LuaUi
{
    class LuaGrid : public MyGUI::Widget, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaGrid);

    protected:
        void initialize() override;

        void updateTemplate() override;
        void updateProperties() override;
        void updateChildren() override;

    private:

    public:
    };
}

#endif // OPENMW_LUAUI_GRID
