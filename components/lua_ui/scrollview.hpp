#ifndef OPENMW_LUAUI_SCROLLVIEW
#define OPENMW_LUAUI_SCROLLVIEW

#include "widget.hpp"

namespace LuaUi
{
    class LuaScrollView : public MyGUI::Widget, public WidgetExtension
    {
        MYGUI_RTTI_DERIVED(LuaScrollView)

    protected:
        void initialize() override;

        void updateTemplate() override;
        void updateProperties() override;
        void updateChildren() override;

    private:
        float mScrollStep;

        WidgetExtension* mScrollBar;
        WidgetExtension* mScrollUpButton;
        WidgetExtension* mScrollDownButton;

        MyGUI::delegates::DelegateFunction<MyGUI::Widget*, int, int, MyGUI::MouseButton>* mScrollGrabDelegate;
        MyGUI::delegates::DelegateFunction<MyGUI::Widget*, int, int, MyGUI::MouseButton>* mScrollDragDelegate;
        MyGUI::delegates::DelegateFunction<MyGUI::Widget*, int, int, MyGUI::MouseButton>* mScrollReleaseDelegate;

        void scrollGrab(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);
        void scrollDrag(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);
        void scrollRelease(MyGUI::Widget*, int left, int top, MyGUI::MouseButton);

        void dragScrollbar(MyGUI::IntPoint ponterPosition);
        
        MyGUI::delegates::DelegateFunction<MyGUI::Widget*, int>* mScrollWheelDelegate;
        MyGUI::delegates::DelegateFunction<MyGUI::Widget*>* mScrollUpDelegate;
        MyGUI::delegates::DelegateFunction<MyGUI::Widget*>* mScrollDownDelegate;

        void scrollWheel(MyGUI::Widget*, int step);
        void scrollUp(MyGUI::Widget*);
        void scrollDown(MyGUI::Widget*);

        void updateScrollbarPosition(float ratio);

        float currentScrollRatio();
        void scrollTo(float ratio);

        MyGUI::IntPoint mGrabPoint;
    };
}

#endif // OPENMW_LUAUI_SCROLLVIEW
