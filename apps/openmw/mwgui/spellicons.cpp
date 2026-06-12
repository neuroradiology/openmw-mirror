#include "spellicons.hpp"

#include <set>

#include <MyGUI_ImageBox.h>

#include <components/esm3/loadmgef.hpp>
#include <components/misc/resourcehelpers.hpp>
#include <components/resource/resourcesystem.hpp>
#include <components/settings/values.hpp>

#include "../mwbase/environment.hpp"
#include "../mwbase/windowmanager.hpp"

#include "../mwworld/class.hpp"
#include "../mwworld/esmstore.hpp"

#include "../mwmechanics/actorutil.hpp"
#include "../mwmechanics/creaturestats.hpp"

namespace MWGui
{
    namespace
    {
        MyGUI::ImageBox* createIcon(MyGUI::Widget& parent, const ESM::RefId& id, std::string_view icon, int size)
        {
            const VFS::Manager& vfs = *MWBase::Environment::get().getResourceSystem()->getVFS();

            const MyGUI::IntCoord coord(0, 0, size, size);
            MyGUI::ImageBox* widget = parent.createWidget<MyGUI::ImageBox>("ImageBox", coord, MyGUI::Align::Default);
            widget->setImageTexture(Misc::ResourceHelpers::correctIconPath(VFS::Path::toNormalized(icon), vfs));

            widget->setUserString("ToolTipType", "ActiveSpellEffect");
            widget->setUserString("ToolTipKey", id.serializeText());
            widget->setVisible(false);

            return widget;
        }
    }

    void SpellIcons::updateWidgets(MyGUI::Widget* parent, bool adjustSize)
    {
        for (auto& [effectId, widget] : mWidgetMap)
        {
            widget->setAlpha(1.f);
        }

        int horizontalOffset = 2;
        constexpr int verticalOffset = 2;
        constexpr int size = 16;

        const MWWorld::ESMStore& store = *MWBase::Environment::get().getESMStore();
        static const float fadeTime = store.get<ESM::GameSetting>().find("fMagicStartIconBlink")->mValue.getFloat();

        std::set<ESM::RefId> activeEffects;

        const MWWorld::Ptr player = MWMechanics::getPlayer();
        const MWMechanics::CreatureStats& stats = player.getClass().getCreatureStats(player);
        for (const auto& params : stats.getActiveSpells())
        {
            for (const auto& source : params.getEffects())
            {
                if (!(source.mFlags & ESM::ActiveEffect::Flag_Applied))
                    continue;
                if (source.mDuration != -1.f && source.mTimeLeft <= 0.f)
                    continue;

                const ESM::RefId effectId = source.mEffectId;
                const ESM::MagicEffect& effect = *store.get<ESM::MagicEffect>().find(effectId);

                if (mWidgetMap.find(effectId) == mWidgetMap.end())
                    mWidgetMap[effectId] = createIcon(*parent, effect.mId, effect.mIcon, size);

                MyGUI::ImageBox& widget = *mWidgetMap[effectId];
                if (activeEffects.emplace(effectId).second)
                {
                    widget.setPosition(horizontalOffset, verticalOffset);
                    widget.setVisible(true);
                    if (source.mDuration >= fadeTime && fadeTime > 0.f)
                        widget.setAlpha(std::min(source.mTimeLeft / fadeTime, 1.f));
                    horizontalOffset += size;
                }
            }
        }

        if (adjustSize)
        {
            const int newWidth = horizontalOffset > 2 ? horizontalOffset + 2 : 0;
            const int diff = parent->getWidth() - newWidth;
            parent->setSize(newWidth, parent->getHeight());
            parent->setPosition(parent->getLeft() + diff, parent->getTop());
        }

        for (auto& [effectId, widget] : mWidgetMap)
        {
            if (!activeEffects.contains(effectId))
                widget->setVisible(false);
        }
    }
}
