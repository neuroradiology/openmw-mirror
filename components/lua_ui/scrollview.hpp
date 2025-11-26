#ifndef OPENMW_LUAUI_SCROLLVIEW
#define OPENMW_LUAUI_SCROLLVIEW

#include <MyGUI_ScrollView.h>

#include "widget.hpp"

namespace LuaUi
{
    class LuaScrollView : public MyGUI::ScrollView, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaScrollView)
        using WidgetExtension::propertyValue;

    protected:
        void updateProperties() override;
        void updateChildren() override;
        MyGUI::IntSize childScalingSize() const override;
    };
}

#endif // OPENMW_LUAUI_SCROLLVIEW
