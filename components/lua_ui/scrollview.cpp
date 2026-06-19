#include "scrollview.hpp"

namespace LuaUi
{
    void LuaScrollView::initialize()
    {
        mScrollGrabDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollGrab);
        mScrollDragDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollDrag);
        mScrollReleaseDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollRelease);
        mScrollWheelDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollWheel);
        mScrollUpDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollUp);
        mScrollDownDelegate = MyGUI::newDelegate(this, &LuaScrollView::scrollDown);
    }

    void LuaScrollView::updateTemplate()
    {
        slot()->widget()->eventMouseWheel -= mScrollWheelDelegate;
        WidgetExtension::updateTemplate();
        slot()->widget()->eventMouseWheel += mScrollWheelDelegate;

        if (mScrollBar)
        {
            mScrollBar->widget()->eventMouseButtonPressed -= mScrollGrabDelegate;
            mScrollBar->widget()->eventMouseDrag -= mScrollDragDelegate;
            mScrollBar->widget()->eventMouseButtonReleased -= mScrollReleaseDelegate;
        }
        if (mScrollUpButton)
            mScrollUpButton->widget()->eventMouseButtonClick -= mScrollUpDelegate;
        if (mScrollDownButton)
            mScrollDownButton->widget()->eventMouseButtonClick -= mScrollDownDelegate;

        mScrollBar = findDeepInTemplates("scrollBar");
        mScrollUpButton = findDeepInTemplates("scrollUp");
        mScrollDownButton = findDeepInTemplates("scrollDown");

        if (mScrollBar)
        {
            mScrollBar->widget()->eventMouseButtonPressed += mScrollGrabDelegate;
            mScrollBar->widget()->eventMouseDrag += mScrollDragDelegate;
            mScrollBar->widget()->eventMouseButtonReleased += mScrollReleaseDelegate;
        }

        if (mScrollUpButton)
            mScrollUpButton->widget()->eventMouseButtonClick += mScrollUpDelegate;

        if (mScrollDownButton)
            mScrollDownButton->widget()->eventMouseButtonClick += mScrollDownDelegate;
    }

    void LuaScrollView::updateProperties()
    {
        mScrollStep = propertyValue("scrollStep", 0.05f);
        WidgetExtension::updateProperties();
    }   

    void LuaScrollView::updateChildren()
    {
        WidgetExtension::updateChildren();
    }

    void LuaScrollView::scrollGrab(MyGUI::Widget*, int left, int top, MyGUI::MouseButton button)
    {
        if (button != MyGUI::MouseButton::Left)
            return;
        mGrabPoint = MyGUI::IntPoint(left, top);
    }

    void LuaScrollView::scrollDrag(MyGUI::Widget*, int left, int top, MyGUI::MouseButton button)
    {
        if (button != MyGUI::MouseButton::Left)
            return;
        dragScrollbar({ left, top });
    }

    void LuaScrollView::scrollRelease(MyGUI::Widget*, int left, int top, MyGUI::MouseButton button)
    {
        if (button != MyGUI::MouseButton::Left)
            return;
        dragScrollbar({ left, top });
    }

    void LuaScrollView::dragScrollbar(MyGUI::IntPoint pointerPosition)
    {
        MyGUI::IntSize barSize = mScrollBar->widget()->getSize();
        MyGUI::IntSize holderSize = mScrollBar->getParent()->widget()->getSize();
        int scrollBarSpace = holderSize.height - barSize.height;
        int offset = pointerPosition.top - mGrabPoint.top;

        MyGUI::IntPoint barPosition = mScrollBar->widget()->getPosition();
        barPosition.top =  std::clamp(barPosition.top + offset, 0, scrollBarSpace);
        mScrollBar->forcePosition(barPosition);
        mScrollBar->updateCoord();

        float ratio = static_cast<float>(barPosition.top + offset) / scrollBarSpace;
        scrollTo(ratio);

        mGrabPoint = pointerPosition;
    }

    void LuaScrollView::scrollWheel(MyGUI::Widget*, int delta) {
        float wheelSteps = delta / 120.0f;
        float ratio = currentScrollRatio();
        ratio = std::clamp(ratio - mScrollStep * wheelSteps, 0.0f, 1.0f);
        scrollTo(ratio);
        updateScrollbarPosition(ratio);
    }

    void LuaScrollView::scrollUp(MyGUI::Widget*)
    {
        float ratio = currentScrollRatio();
        ratio = std::max(0.0f, ratio - mScrollStep);
        scrollTo(ratio);
        updateScrollbarPosition(ratio);
    }

    void LuaScrollView::scrollDown(MyGUI::Widget*)
    {
        float ratio = currentScrollRatio();
        ratio = std::min(1.0f, ratio + mScrollStep);
        scrollTo(ratio);
        updateScrollbarPosition(ratio);
    }

    float LuaScrollView::currentScrollRatio()
    {
        if (slot() == this)
            return 0.0f;
        MyGUI::IntSize containerSize = slot()->getParent()->widget()->getSize();
        MyGUI::IntSize canvasSize = slot()->widget()->getSize();
        MyGUI::IntPoint canvasPosition = slot()->widget()->getPosition();
         
        float ratio = static_cast<float>(-canvasPosition.top) / (std::max(1, canvasSize.height - containerSize.height));
        return std::clamp(ratio, 0.0f, 1.0f);
    }

    void LuaScrollView::scrollTo(float ratio)
    {
        int offset = 0;
        if (slot() != this)
        {
            MyGUI::IntSize containerSize = slot()->getParent()->widget()->getSize();
            MyGUI::IntSize canvasSize = slot()->widget()->getSize();
            offset = std::max(0, static_cast<int>(ratio * (canvasSize.height - containerSize.height)));
        }
        MyGUI::IntPoint canvasPosition = slot()->widget()->getPosition();
        slot()->forcePosition({ canvasPosition.left, -offset });
        slot()->updateCoord();
    }

    void LuaScrollView::updateScrollbarPosition(float ratio)
    {
        if (!mScrollBar)
            return;
        MyGUI::IntSize barSize = mScrollBar->widget()->getSize();
        MyGUI::IntSize holderSize = mScrollBar->getParent()->widget()->getSize();
        MyGUI::IntPoint barPostiion = mScrollBar->widget()->getPosition();
        barPostiion.top = ratio * (holderSize.height - barSize.height);
        mScrollBar->forcePosition(barPostiion);
        mScrollBar->updateCoord();
    }
}
