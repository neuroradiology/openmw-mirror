#include "scrollview.hpp"

#include "alignment.hpp"

namespace LuaUi
{
    void LuaScrollView::updateProperties()
    {
        bool scrollV = propertyValue("scrollV", true);
        bool scrollH = propertyValue("scrollH", false);
        std::string baseSkin = propertyValue("skin", std::string("MW_ScrollView"));

        // Determine skin based on scroll directions
        std::string skin = baseSkin;
        if (scrollV && scrollH)
            skin = baseSkin + "VH";
        else if (scrollH)
            skin = baseSkin + "H";

        changeWidgetSkin(skin);

        Alignment horizontal(propertyValue("contentAlignH", Alignment::Start));
        Alignment vertical(propertyValue("contentAlignV", Alignment::Start));
        setCanvasAlign(alignmentToMyGui(horizontal, vertical));

        setVisibleVScroll(scrollV);
        setVisibleHScroll(scrollH);

        // Handle manual canvas size if provided
        mManualCanvasSize = propertyValue("contentSize", MyGUI::IntSize());
        if (mManualCanvasSize.width > 0 || mManualCanvasSize.height > 0)
            setCanvasSize(mManualCanvasSize);

        WidgetExtension::updateProperties();
    }

    void LuaScrollView::updateChildren()
    {
        WidgetExtension::updateChildren();

        // Skip auto-calculation if manual size is set
        if (mManualCanvasSize.width > 0 || mManualCanvasSize.height > 0)
            return;

        // Auto-calculate canvas size from children
        MyGUI::IntSize canvasSize = MyGUI::IntSize();
        for (const auto* child : children())
        {
            MyGUI::IntCoord coord = child->calculateCoord();
            canvasSize.width = std::max(canvasSize.width, coord.left + coord.width);
            canvasSize.height = std::max(canvasSize.height, coord.top + coord.height);
        }

        setCanvasSize(canvasSize);
    }

    MyGUI::IntSize LuaScrollView::childScalingSize() const
    {
        return getCanvasSize();
    }
}