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

        WidgetExtension::updateProperties();
    }

    void LuaScrollView::updateChildren()
    {
        WidgetExtension::updateChildren();

        MyGUI::IntSize canvasSize = MyGUI::IntSize();
        for (const auto* child : children())
        {
            MyGUI::IntCoord coord = child->calculateCoord();
            canvasSize.width = std::max(canvasSize.width, coord.left + coord.width);
            canvasSize.height = std::max(canvasSize.height, coord.top + coord.height);
        }

        // Allow manual override of canvas size
        MyGUI::IntSize manualCanvasSize = propertyValue("contentSize", MyGUI::IntSize());
        if (manualCanvasSize.width > 0 || manualCanvasSize.height > 0)
            canvasSize = manualCanvasSize;

        setCanvasSize(canvasSize);
    }

    MyGUI::IntSize LuaScrollView::childScalingSize() const
    {
        return getCanvasSize();
    }
}