#ifndef OPENMW_LUAUI_SCROLLVIEW
#define OPENMW_LUAUI_SCROLLVIEW

#include "alignment.hpp"
#include "widget.hpp"
#include <MyGUI_ScrollView.h>

namespace LuaUi
{
    class LuaScrollView : public MyGUI::ScrollView, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaScrollView)

    public:
        void initialize() override;
        void updateProperties() override;
    };
}

#endif // OPENMW_LUAUI_SCROLLVIEW
