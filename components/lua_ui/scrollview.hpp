#ifndef OPENMW_LUAUI_SCROLLVIEW
#define OPENMW_LUAUI_SCROLLVIEW

#include <MyGUI_ScrollView.h>
#include "alignment.hpp"
#include "widget.hpp"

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
