#ifndef OPENMW_LUAUI_SCROLLVIEW
#define OPENMW_LUAUI_SCROLLVIEW

#include "widget.hpp"

namespace LuaUi
{
    class LuaScrollView : public MyGUI::Widget, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaScrollView)

    protected:
        void updateTemplate() override;
        void updateProperties() override;
        void updateChildren() override;

    private:
        float mScrollStep;

        WidgetExtension* mCanvas;
        WidgetExtension* mScrollBar;
        WidgetExtension* mScrollUpButton;
        WidgetExtension* mScrollDownButton;

        void scrollGrab(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);
        void scrollDrag(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);
        void scrollRelease(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);

        void scrollWheel(MyGUI::Widget*, int step);
        void scrollUp(MyGUI::Widget*);
        void scrollDown(MyGUI::Widget*);

        void dragScrollbar(MyGUI::IntPoint ponterPosition);

        void updateScrollbarPosition(float ratio);

        float currentScrollRatio();
        void scrollTo(float ratio);

        MyGUI::IntPoint mGrabPoint;
    };
}

#endif // OPENMW_LUAUI_SCROLLVIEW
