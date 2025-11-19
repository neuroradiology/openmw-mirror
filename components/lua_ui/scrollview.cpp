#include "scrollview.hpp"

namespace LuaUi
{
    void LuaScrollView::initialize()
    {
        WidgetExtension::initialize();
    }

    void LuaScrollView::updateProperties()
    {
        bool scrollV = propertyValue("scrollV", true);
        bool scrollH = propertyValue("scrollH", false);

        if (scrollV && scrollH)
            changeWidgetSkin("MW_ScrollViewVH");
        else if (scrollH)
            changeWidgetSkin("MW_ScrollViewH");
        else
            changeWidgetSkin("MW_ScrollView");

        setCanvasSize(propertyValue("canvasSize", MyGUI::IntSize(0, 0)));
        Alignment horizontal(propertyValue("canvasAlignH", Alignment::Start));
        Alignment vertical(propertyValue("canvasAlignV", Alignment::Start));
        setCanvasAlign(alignmentToMyGui(horizontal, vertical));
        setVisibleVScroll(scrollV);
        setVisibleHScroll(scrollH);

        WidgetExtension::updateProperties();
    }
}