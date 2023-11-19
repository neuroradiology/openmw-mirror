#include "scrollview.hpp"

namespace LuaUi
{
    void LuaScrollView::updateTemplate()
    {
        WidgetExtension::updateTemplate();
        if (mScrollBar)
        {
            mScrollBar->widget()->eventMouseDrag.clear();
        }
        if (mScrollUpButton)
            mScrollUpButton->widget()->eventMouseButtonClick.clear();
        if (mScrollDownButton)
            mScrollDownButton->widget()->eventMouseButtonClick.clear();

        mScrollBar = findDeepInTemplates("scrollBar");
        mScrollUpButton = findDeepInTemplates("scrollUp");
        mScrollDownButton = findDeepInTemplates("scrollDown");

        if (mScrollBar)
        {
            mScrollBar->widget()->eventMouseButtonPressed += MyGUI::newDelegate(this, &LuaScrollView::scrollGrab);
            mScrollBar->widget()->eventMouseDrag += MyGUI::newDelegate(this, &LuaScrollView::scrollDrag);
            mScrollBar->widget()->eventMouseButtonReleased += MyGUI::newDelegate(this, &LuaScrollView::scrollRelease);
        }

        if (mScrollUpButton)
            mScrollUpButton->widget()->eventMouseButtonClick += MyGUI::newDelegate(this, &LuaScrollView::scrollUp);

        if (mScrollDownButton)
            mScrollDownButton->widget()->eventMouseButtonClick += MyGUI::newDelegate(this, &LuaScrollView::scrollDown);
    }

    void LuaScrollView::updateProperties()
    {
        mScrollStep = propertyValue("scrollStep", 0.05f);
        WidgetExtension::updateProperties();
    }   

    void LuaScrollView::updateChildren()
    {
        WidgetExtension::updateChildren();
        mCanvas = findDeep("scrollCanvas");
        if (!mCanvas)
            throw std::domain_error("ScrollView widget must have a child with scrollCanvas external");
        mCanvas->widget()->eventMouseWheel += MyGUI::newDelegate(this, &LuaScrollView::scrollWheel);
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
        MyGUI::IntSize containerSize = mCanvas->getParent()->widget()->getSize();
        MyGUI::IntSize canvasSize = mCanvas->widget()->getSize();
        MyGUI::IntPoint canvasPosition = mCanvas->widget()->getPosition();
         
        float ratio = static_cast<float>(-canvasPosition.top) / (std::max(1, canvasSize.height - containerSize.height));
        return std::clamp(ratio, 0.0f, 1.0f);
    }

    void LuaScrollView::scrollTo(float ratio)
    {
        MyGUI::IntSize containerSize = mCanvas->getParent()->widget()->getSize();
        MyGUI::IntSize canvasSize = mCanvas->widget()->getSize();
        int offset = std::max(0, static_cast<int>(ratio * (canvasSize.height - containerSize.height)));
        MyGUI::IntPoint canvasPosition = mCanvas->widget()->getPosition();
        mCanvas->forcePosition({ canvasPosition.left, -offset });
        mCanvas->updateCoord();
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
