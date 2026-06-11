local async = require('openmw.async')
local core = require('openmw.core')
local auxUi = require('openmw_aux.ui')
local util = require('openmw.util')
local types = require('openmw.types')
local ui = require('openmw.ui')
local self = require('openmw.self')
local storage = require('openmw.storage')
local I = require('openmw.interfaces')
local constants = require('scripts.omw.mwui.constants')

-- Short-hands
local Player = types.Player
local Actor = types.Actor
local Apparatus = types.Apparatus
local Container = types.Container
local Door = types.Door
local Potion = types.Potion
local Armor = types.Armor
local Book = types.Book
local Weapon = types.Weapon
local Clothing = types.Clothing
local Ingredient = types.Ingredient
local Lockable = types.Lockable
local Light = types.Light
local Miscellaneous = types.Miscellaneous
local NPC = types.NPC
local Lockpick = types.Lockpick
local Repair = types.Repair
local Probe = types.Probe
local Item = types.Item
local V2 = util.vector2

local Tooltips = {}

Tooltips.BackgroundColorNormal = constants.backgroundColor
Tooltips.BackgroundColorOwned = constants.negativeColor

local rebalanceSection = storage.globalSection('OMWGameplayRebalance')

local rebalanceSoulGems = false

local function updateSettings()
    rebalanceSoulGems = rebalanceSection:get('rebalanceSoulGemValue')

    core._setRebalanceSoulGemValue(rebalanceSoulGems)
end

rebalanceSection:subscribe(async:callback(updateSettings))

local CONTENT =
{
    ActiveEffects = 'ActiveEffects',
    ArmorRating = 'ArmorRating',
    LevelAttributeIncreases = 'LevelAttributeIncreases',
    Banner = 'Banner',
    Caption = 'Caption',
    CastCost = 'CastCost',
    ChargeMeter = 'ChargeMeter',
    ChopDamage = 'ChopDamage',
    Condition = 'Condition',
    Damage = 'Damage',
    Description = 'Description',
    EmptyLine = 'EmptyLine',
    EnchantmentType = 'EnchantmentType',
    EXPELLED = 'EXPELLED',
    FactionFavoriteSkills = 'FactionFavoriteSkills',
    FactionFavoriteSkillsList = 'FactionFavoriteSkillsList',
    FactionNextRank = 'FactionNextRank',
    FactionNextRankAttributes = 'FactionNextRankAttributes',
    FactionNextRankSkills = 'FactionNextRankSkills',
    FactionRank = 'FactionRank',
    Header = 'Header',
    Icon = 'Icon',
    ProgressBar = 'ProgressBar',
    Lock = 'Lock',
    MagicEffects = 'MagicEffects',
    MapNote = 'MapNote',
    Quality = 'Quality',
    School = 'School',
    Specialization = 'Specialization',
    SkillList = 'SkillList',
    SkillMaxed = 'SkillMaxed',
    SpellList = 'SpellList',
    SlashDamage = 'SlashDamage',
    Teleport = 'Teleport',
    ThrustDamage = 'ThrustDamage',
    Trap = 'Trap',
    Value = 'Value',
    WeaponType = 'WeaponType',
    Weight = 'Weight',
}
Tooltips.CONTENT = CONTENT
Tooltips.TYPE =
{
    ActiveSpellEffect = 'ActiveSpellEffect',
    Attribute = 'Attribute',
    BirthSign = 'BirthSign',
    Caption = 'Caption',
    CaptionOneLine = 'CaptionOneLine',
    Class = 'Class',
    Faction = 'Faction',
    HandToHand = 'HandToHand',
    Level = 'Level',
    MagicEffect = 'MagicEffect',
    MapMarker = 'MapMarker',
    None = 'None',
    Object = 'Object',
    Race = 'Race',
    Record = 'Record',
    Skill = 'Skill',
    Specialization = 'Specialization',
    Spell = 'Spell',
    Stat = 'Stat',
}

local resources =
{
    handToHandNormal = ui.texture{path = 'icons/k/stealth_handtohand.dds'},
    handToHandWerewolf = ui.texture{path = 'icons/k/tx_werewolf_hand.dds'},
    healthIcon = ui.texture{path = 'icons/k/health.dds'},
    magickaIcon = ui.texture{path = 'icons/k/magicka.dds'},
    fatigueIcon = ui.texture{path = 'icons/k/fatigue.dds'},
    doorIcon = ui.texture{path = 'textures/door_icon.dds', size = V2(8,8)}
}

local gmsts =
{
    'fCombatDistance',
    'fWortChanceValue',
}
local l10nContext = core.l10n('OMWEngine')
local function getLocalizedString(s)
    return l10nContext(s)
end

local enchantmentTypeStrings = {
    [core.magic.ENCHANTMENT_TYPE.CastOnStrike] = getLocalizedString('ItemCastWhenStrikes'),
    [core.magic.ENCHANTMENT_TYPE.CastOnUse] = getLocalizedString('ItemCastWhenUsed'),
    [core.magic.ENCHANTMENT_TYPE.CastOnce] = getLocalizedString('ItemCastOnce'),
    [core.magic.ENCHANTMENT_TYPE.ConstantEffect] = getLocalizedString('ItemCastConstant'),
}

local weaponTypeToSkill = {
    [Weapon.TYPE.Arrow] = 'marksman',
    [Weapon.TYPE.AxeOneHand] = 'axe',
    [Weapon.TYPE.AxeTwoHand] = 'axe',
    [Weapon.TYPE.BluntOneHand] = 'bluntweapon',
    [Weapon.TYPE.BluntTwoClose] = 'bluntweapon',
    [Weapon.TYPE.BluntTwoWide] = 'bluntweapon',
    [Weapon.TYPE.Bolt] = 'marksman',
    [Weapon.TYPE.LongBladeOneHand] = 'longblade',
    [Weapon.TYPE.LongBladeTwoHand] = 'longblade',
    [Weapon.TYPE.MarksmanBow] = 'marksman',
    [Weapon.TYPE.MarksmanCrossbow] = 'marksman',
    [Weapon.TYPE.MarksmanThrown] = 'marksman',
    [Weapon.TYPE.ShortBladeOneHand] = 'shortblade',
    [Weapon.TYPE.SpearTwoWide] = 'spear',
}
local skillToName = {}
for _, record in pairs(core.stats.Skill.records) do
    skillToName[record.id] = record.name
end

local twoHanded = {
    [Weapon.TYPE.AxeTwoHand] = true,
    [Weapon.TYPE.BluntTwoClose] = true,
    [Weapon.TYPE.BluntTwoWide] = true,
    [Weapon.TYPE.LongBladeTwoHand] = true,
    [Weapon.TYPE.SpearTwoWide] = true,
}

local oneHanded = {
    [Weapon.TYPE.AxeOneHand] = true,
    [Weapon.TYPE.BluntOneHand] = true,
    [Weapon.TYPE.LongBladeOneHand] = true,
    [Weapon.TYPE.ShortBladeOneHand] = true,
}

local isMelee = {
    [Weapon.TYPE.AxeOneHand] = true,
    [Weapon.TYPE.AxeTwoHand] = true,
    [Weapon.TYPE.BluntOneHand] = true,
    [Weapon.TYPE.BluntTwoClose] = true,
    [Weapon.TYPE.BluntTwoWide] = true,
    [Weapon.TYPE.LongBladeTwoHand] = true,
    [Weapon.TYPE.LongBladeOneHand] = true,
    [Weapon.TYPE.ShortBladeOneHand] = true,
    [Weapon.TYPE.SpearTwoWide] = true,
}

local isMarksman = {
    [Weapon.TYPE.MarksmanBow] = true,
    [Weapon.TYPE.MarksmanCrossbow] = true,
    [Weapon.TYPE.MarksmanThrown] = true,
}

local isAmmo = {
    [Weapon.TYPE.Arrow] = true,
    [Weapon.TYPE.Bolt] = true,
}

local noHealth = {
    [Weapon.TYPE.Arrow] = true,
    [Weapon.TYPE.Bolt] = true,
    [Weapon.TYPE.MarksmanThrown] = true,
}

local hasCondition = {
    [Weapon] = true,
    [Armor] = true,
}

local hasUses = {
    [Lockpick] = true,
    [Probe] = true,
    [Repair] = true,
}

local magnitudeDisplayTypes =
{
    None = 'None',
    TimesInt = 'TimesInt',
    Feet = 'Feet',
    Level = 'Level',
    Percentage = 'Percentage',
    Points = 'Points',
}

-- To keep from going mad filling out this table
-- only fill out effects that DON'T return 'Points'
-- Leaving None to be determined by .hasMagnitude
local mgefMagnitudeDisplayType =
{
    -- Feet
    [core.magic.EFFECT_TYPE.DetectAnimal] = magnitudeDisplayTypes.Feet,
    [core.magic.EFFECT_TYPE.DetectEnchantment] = magnitudeDisplayTypes.Feet,
    [core.magic.EFFECT_TYPE.DetectKey] = magnitudeDisplayTypes.Feet,
    [core.magic.EFFECT_TYPE.Telekinesis] = magnitudeDisplayTypes.Feet,
    -- Level
    [core.magic.EFFECT_TYPE.CommandCreature] = magnitudeDisplayTypes.Level,
    [core.magic.EFFECT_TYPE.CommandHumanoid] = magnitudeDisplayTypes.Level,
    -- Times Int
    [core.magic.EFFECT_TYPE.FortifyMaximumMagicka] = magnitudeDisplayTypes.TimesInt,
    -- Percentage
    [core.magic.EFFECT_TYPE.Blind] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.Chameleon] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.Dispel] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.Reflect] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistBlightDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistCommonDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistCorprusDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistFire] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistFrost] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistMagicka] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistNormalWeapons] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistParalysis] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistPoison] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.ResistShock] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToBlightDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToCommonDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToCorprusDisease] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToFire] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToFrost] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToMagicka] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToNormalWeapons] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToPoison] = magnitudeDisplayTypes.Percentage,
    [core.magic.EFFECT_TYPE.WeaknessToShock] = magnitudeDisplayTypes.Percentage,
}

Tooltips.getMagnitudeDisplayType = function(mgef)
    return mgefMagnitudeDisplayType[mgef.id] or magnitudeDisplayTypes.Points
end

local weaponTypeToName = {}
for key,type in pairs(Weapon.TYPE) do
    local skill = weaponTypeToSkill[type]
    local s = skillToName[skill]
    if twoHanded[type] then
        s = s..', '..getLocalizedString('TwoHanded')
    end
    if oneHanded[type] then
        s = s..', '..getLocalizedString('OneHanded')
    end
    weaponTypeToName[type] = s
end


for _, gmst in ipairs(gmsts) do
    gmsts[gmst] = core.getGMST(gmst)
end


local function getAnyRecord(id)
    -- We do not have a convenient way to translate a record ID to a record without knowing its type.
    -- So iterate over all existing types until we find the right one
    for _, t in pairs(types) do
        if t.record then
            local record = t.record(id)
            if record then
                if record.enchant then
                    return record, t, core.magic.enchantments.records[record.enchant]
                else
                    return record, t, nil
                end
            end
        end
    end
end

local function soulGemValue(soul, baseValue)
    if rebalanceSoulGems then
        -- use the 'soul gem value rebalance' formula from the Morrowind Code Patch
        return 0.0001 * math.pow(soul.soulValue, 3) + 2 * soul.soulValue
    else
        return (baseValue or 0) * soul.soulValue
    end
end

-- Convenience function to generate a complete description of any record or gameObject from a tooltip table
local function describe(tooltip)
    local obj = tooltip.object
    local record = nil
    local enchantment = nil
    local id = nil
    local t = nil
    local soul = nil
    local value = nil
    if tooltip.type == Tooltips.TYPE.Object then
        t = obj.type
        record = t.record(obj)
        id = obj.recordId
        if record.enchant then
            enchantment = core.magic.enchantments.records[record.enchant]
        end
        if Item.objectIsInstance(obj) then
            local itemData = Item.itemData(obj)
            soul = itemData.soul
            if soul then
                soul = getAnyRecord(soul)
                value = soulGemValue(soul, record.value)
            end
        end
    elseif tooltip.type == Tooltips.TYPE.Record then
        record, t, enchantment = getAnyRecord(string.lower(tooltip.key))
        id = tooltip.key
    elseif tooltip.type == Tooltips.TYPE.Skill then
        record = core.stats.Skill.record(string.lower(tooltip.key))
        id = tooltip.key
    elseif tooltip.type == Tooltips.TYPE.Attribute then
        record = core.stats.Attribute.record(string.lower(tooltip.key))
        id = tooltip.key
    elseif tooltip.type == Tooltips.TYPE.Spell then
        record = core.magic.spells.record(string.lower(tooltip.key))
        id = tooltip.key
    elseif tooltip.type == Tooltips.TYPE.MagicEffect then
        record = core.magic.effects.record(string.lower(tooltip.key))
        id = tooltip.key
    end
    return {
        obj = obj,
        record = record,
        enchantment = enchantment,
        id = id,
        type = t,
        soul = soul,
        value = value or record.value,
    }
end

local function damageRangeString(record, type, name)
    local min = record[type..'MinDamage']
    local max = record[type..'MaxDamage']
    if min and max then
        return name..': '..tostring(min)..' - '..tostring(max)
    end
    return nil
end

local function hasHealth(description)
    if hasUses[description.type] then
        return getLocalizedString('Uses'), tostring(description.record.maxCondition)
    elseif description.type == Armor or (description.type == Weapon and not noHealth[description.record.type]) then
        return getLocalizedString('Condition'), tostring(description.record.health)
    end
    return nil, nil
end

local function textHeader(text, name)
    return {
        template = I.MWUI.templates.textHeader,
        name = name,
        props = {
            text = text,
            textAlignH = ui.ALIGNMENT.Center
        }
    }
end

local function textNormalStretchCenter(text, name)
    return {
        template = I.MWUI.templates.textNormal,
        name = name,
        props = {
            text = text,
            textAlignH = ui.ALIGNMENT.Center,
            autoSize = false,
            size = V2(0, 16),
        },
        external = {
            stretch = 1,
        }
    }
end

local function textNormal(text, name)
    return {
        template = I.MWUI.templates.textNormal,
        name = name,
        props = {
            text = text,
            textAlignH = ui.ALIGNMENT.Center
        }
    }
end

local function textParagraph(text, name)
    return {
        template = I.MWUI.templates.textParagraph,
        name = name,
        props = {
            text = text,
            size = V2(400, 0),
        }
    }
end


local centerFlex = {
    type = ui.TYPE.Flex,
    props = {
        arrange = ui.ALIGNMENT.Center,
    },
    external = {
        slot = true,
    },
}

local nameWithArgument = {
    [core.magic.EFFECT_TYPE.AbsorbAttribute] = 'AbsorbEffectName',
    [core.magic.EFFECT_TYPE.AbsorbSkill] = 'AbsorbEffectName',
    [core.magic.EFFECT_TYPE.DamageAttribute] = 'DamageEffectName',
    [core.magic.EFFECT_TYPE.DamageSkill] = 'DamageEffectName',
    [core.magic.EFFECT_TYPE.DrainAttribute] = 'DrainEffectName',
    [core.magic.EFFECT_TYPE.DrainSkill] = 'DrainEffectName',
    [core.magic.EFFECT_TYPE.FortifyAttribute] = 'FortifyEffectName',
    [core.magic.EFFECT_TYPE.FortifySkill] = 'FortifyEffectName',
    [core.magic.EFFECT_TYPE.RestoreAttribute] = 'RestoreEffectName',
    [core.magic.EFFECT_TYPE.RestoreSkill] = 'RestoreEffectName',
}

Tooltips.magicEffectName = function(effect)
    local mgef = effect.effect
    local namePattern = nameWithArgument[mgef.id]
    if not namePattern then
        return mgef.name
    end
    local argument = "Unknown"
    if mgef.hasAttribute then
        local record = core.stats.Attribute.record(effect.affectedAttribute)
        if record then
            argument = record.name
        end
    elseif mgef.hasSkill then
        local record = core.stats.Skill.record(effect.affectedSkill)
        if record then
            argument = record.name
        end
    end
    return l10nContext(namePattern, {argument = argument})
end

Tooltips.effectHeader = function(content, mgef)
    local tex = ui.texture{path = mgef.icon}
    local icon = {
        template = I.MWUI.templates.paddingThick,
        content = ui.content{{
            type = ui.TYPE.Image,
            props = {
                resource = tex,
                size = util.vector2(16, 16),
            },
        }},
    }
    local flex = {
        type = ui.TYPE.Flex,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = ui.content{
            icon,
            textHeader(mgef.name),
        }
    }
    content:add(flex)
end

Tooltips.effectDescription = function(content, effect, noTarget, noMagnitude, noDuration)
    local mgef = effect.effect
    local tex = ui.texture{path = mgef.icon}
    local icon = {
        template = I.MWUI.templates.paddingThick,
        content = ui.content{{
            type = ui.TYPE.Image,
            props = {
                resource = tex,
                size = util.vector2(16, 16),
            },
        }},
    }

    local effectString = Tooltips.magicEffectName(effect)
    if mgef.hasMagnitude and not noMagnitude then
        effectString = effectString..' '
        local min = effect.magnitudeMin
        local max = effect.magnitudeMax
        if min ~= max then
            effectString = effectString..tostring(min)..' '..getLocalizedString('To')..' '
        end
        effectString = effectString..tostring(max)..' '
        if not mgefMagnitudeDisplayType[mgef.id] then
            -- Points
            if max == 1 then
                effectString = effectString..getLocalizedString('point')
            else
                effectString = effectString..getLocalizedString('points')
            end
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Feet then
            effectString = effectString..getLocalizedString('feet')
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Level then
            if max == 1 then
                effectString = effectString..getLocalizedString('Level')
            else
                effectString = effectString..getLocalizedString('Levels')
            end
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Percentage then
            effectString = effectString..getLocalizedString('percent')
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.TimesInt then
            effectString = effectString..getLocalizedString('XTimesINT')
        end
    end

    if mgef.hasDuration and not noDuration then
        effectString = effectString..' '..tostring(effect.duration)..' '
        if effect.duration == 1 then
            effectString = effectString..getLocalizedString('second')
        else
            effectString = effectString..getLocalizedString('seconds')
        end
    end

    if not noTarget then
        effectString = effectString..' '..getLocalizedString('On')..' '
        if effect.range == core.magic.RANGE.Self then
            effectString = effectString..getLocalizedString('RangeSelf')
        elseif effect.range == core.magic.RANGE.Target then
            effectString = effectString..getLocalizedString('RangeTarget')
        elseif effect.range == core.magic.RANGE.Touch then
            effectString = effectString..getLocalizedString('RangeTouch')
        end
    end

    local text = textNormal(effectString)
    local flex = {
        type = ui.TYPE.Flex,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = ui.content{
            icon,
            text,
        }
    }
    content:add(flex)

    -- TODO: Needs target description ('on self', etc.)
end

Tooltips.magicEffects = function(content, effects, noTarget, noMagnitude, noDuration, maxIndex)
    local effectLines = ui.content{}
    if maxIndex == nil then
        maxIndex = #effects
    end
    for i, effect in ipairs(effects) do
        if i <= maxIndex then
            Tooltips.effectDescription(effectLines, effect, noTarget, noMagnitude, noDuration)
        else
            effectLines:add(textNormal('?'))
        end
    end
    content:add{
        type = ui.TYPE.Flex,
        name = CONTENT.MagicEffects,
        props = {
            arrange = ui.ALIGNMENT.Center,
        },
        content = effectLines,
    }
end

Tooltips.progressBar = function(color, current, max, barWidth)
    if not barWidth then
        barWidth = 204
    end
    local chargeText = getLocalizedString('Charge')
    local chargeBarText = Tooltips.formatNoDecimal(current)..'/'..Tooltips.formatNoDecimal(max)
    local chargeWidth = math.max(0, math.min(1, current / max)) * barWidth
    return {
        template = I.MWUI.templates.box,
        content = ui.content{{
            type = ui.TYPE.Widget,
            props = {
                size = V2(204, 16),
            },
            content = ui.content{
            {
                template = I.MWUI.templates.textNormal,
                props = {
                    text = chargeBarText,
                    textShadow = true,
                    textAlignH = ui.ALIGNMENT.Center,
                    textAlignV = ui.ALIGNMENT.Center,
                    -- relativePosition + anchor would have been simpler, but text coming out of
                    -- text widgets are slightly misaligned and need to be manually raised 2 pixels
                    autoSize = false,
                    relativeSize = V2(1, 1),
                    position = V2(0, -2),
                }
            },
            {
                type = ui.TYPE.Image,
                props = {
                    size = V2(chargeWidth, 16),
                    resource = constants.menuBarGray,
                    color = color,
                },
            },
            },
        }}
    }
end

Tooltips.chargeMeter = function(content, description)
    local enchant = description.enchantment
    local chargeCurrent = enchant.charge
    local chargeMax = enchant.charge
    if chargeMax > 0 then
        if description.obj then
            local itemData = Item.itemData(description.obj)
            chargeCurrent = itemData.enchantmentCharge
        end
        local chargeText = getLocalizedString('Charge')
        content:add{
            type = ui.TYPE.Flex,
            name = CONTENT.ChargeMeter,
            props = {
                horizontal = true,
            },
            content = ui.content{
                textNormal(chargeText),
                I.MWUI.templates.intervalWindow,
                Tooltips.progressBar(constants.healthColor, chargeCurrent, chargeMax),
            }
        }
    end
end

local function alchemySkill()
    return NPC.stats.skills.alchemy(self.object).modified
end

local function maxPotionEffects()
    local multiplier = math.floor(alchemySkill() / gmsts.fWortChanceValue)
    return 2 * multiplier
end

local function maxIngredientEffects()
    return math.floor(alchemySkill() / gmsts.fWortChanceValue)
end

Tooltips.header = function(content, description)
    local text = description.record.name
    if #text == 0 then return end
    if description.obj and description.obj.count > 1 then
        text = text..' ('..tostring(description.obj.count)..')'
    end
    if description.soul then
        text = text..' ('..description.soul.name..')'
    end
    local header = ui.content{}
    if description.obj
        and Item.objectIsInstance(description.obj)
        and not description.obj.parentContainer
        and description.record.icon then
        -- This item is not in a container. In this case specifically we should
        -- add the object's icon to the tooltip header.
        header:add{
            type = ui.TYPE.Image,
            name = CONTENT.Icon,
            props = {
                resource = ui.texture{path = description.record.icon},
                size = V2(32, 32),
            }
        }
        header:add(I.MWUI.templates.interval)
    end
    header:add(textHeader(text, 'Title'))

    content:insert(1, {
        type = ui.TYPE.Flex,
        name = CONTENT.Header,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = header
    })
    content:insert(2, I.MWUI.templates.interval)
end

Tooltips.fullHeader = function(content, icon, title, subtitle)
    local header = ui.content{}
    header:add{
        type = ui.TYPE.Image,
        name = CONTENT.Icon,
        props = {
            resource = ui.texture{path = icon},
            size = V2(32, 32),
        }
    }
    header:add(I.MWUI.templates.intervalWindow)
    if subtitle then
        header:add{
            type = ui.TYPE.Flex,
            props = {
                arrange = ui.ALIGNMENT.Start,
            },
            content = ui.content{
                textHeader(title, 'Title'),
                textNormal(subtitle, 'Subtitle'),
            }
        }
    else
        header:add(textHeader(title, 'Title'))
    end

    content:insert(1, {
        type = ui.TYPE.Flex,
        name = CONTENT.Header,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = header
    })
    content:insert(2, I.MWUI.templates.intervalWindow)
end

Tooltips.skillHeader = function(content, description)
    local header = ui.content{}
    header:add{
        type = ui.TYPE.Image,
        name = 'Icon',
        props = {
            resource = ui.texture{path = description.record.icon},
            size = V2(32, 32),
        }
    }
    header:add(I.MWUI.templates.intervalWindow)
    local governingAttribute = core.stats.Attribute.record(description.record.attribute)
    header:add{
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Start,
        },
        content = ui.content{
            textHeader(description.record.name, 'Title'),
            textNormal(getLocalizedString('GoverningAttribute')..': '..governingAttribute.name, 'GoverningAttribute'),
        }
    }

    content:insert(1, {
        type = ui.TYPE.Flex,
        name = CONTENT.Header,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = header
    })
    content:insert(2, I.MWUI.templates.intervalWindow)
end

Tooltips.description = function(content, description)
    content:add(textParagraph(description.record.description, CONTENT.Description))
end

Tooltips.skillProgress = function(content, skillId)
    local skill = NPC.stats.skills[string.lower(skillId)](self.object)
    if skill.base < 100 then
        local current = skill.progress * 100
        local bar = Tooltips.progressBar(constants.healthColor, current, 100)
        content:add{
            type = ui.TYPE.Flex,
            name = CONTENT.ProgressBar,
            props = {
                arrange = ui.ALIGNMENT.Center,
            },
            external = {
                stretch = 1,
            },
            content = ui.content{
                textHeader(getLocalizedString('SkillProgress')),
                I.MWUI.templates.intervalWindow,
                bar,
            },
        }
    else
        content:add(textNormalStretchCenter(getLocalizedString('SkillMaxed'), CONTENT.SkillMaxed))
    end
end

Tooltips.itemWeight = function(content, description)
    local text = getLocalizedString('Weight')..': '..Tooltips.formatOneDecimal(description.record.weight)
    if description.obj and Armor.objectIsInstance(description.obj) then
        local armorSkill = I.Combat.getArmorSkill(description.obj)
        local weightClass = core.stats.Skill.record(armorSkill).name
        if armorSkill == 'lightarmor' then
            weightClass = getLocalizedString('Light')
        elseif armorSkill == 'mediumarmor' then
            weightClass = getLocalizedString('Medium')
        elseif armorSkill == 'heavyarmor' then
            weightClass = getLocalizedString('Heavy')
        end
        text = text..' ('..weightClass..')'
    end
    content:add(textNormal(text, CONTENT.Weight))
end

Tooltips.itemValue = function(content, description)
    content:add(textNormal(getLocalizedString('Value')..': '..tostring(description.value)), CONTENT.Value)
end

Tooltips.itemCondition = function(content, description)
    local conditionString, maxConditionString = hasHealth(description)
    local minConditionString = maxConditionString
    if description.obj then
        minConditionString = tostring(Item.itemData(description.obj).condition)
    end
    if conditionString then
        content:add(textNormal(conditionString..': '..minConditionString..'/'..maxConditionString, CONTENT.Condition))
    end
end

Tooltips.enchantment = function(content, description, noCharge)
    if description.enchantment then
        local enchant = description.enchantment
        content:add(textNormal(enchantmentTypeStrings[enchant.type], CONTENT.EnchantmentType))

        local noTarget = false
        local noMagnitude = false
        local noDuration = false

        if enchant.type == core.magic.ENCHANTMENT_TYPE.ConstantEffect then
            noTarget = true
            noDuration = true
        end

        Tooltips.magicEffects(content, description.enchantment.effects, noTarget, noMagnitude, noDuration)
        if not noCharge then
            Tooltips.chargeMeter(content, description)
        end
    end
end

Tooltips.school = function(content, description)
    local school = description.record.effects[1].effect.school
    local skill = core.stats.Skill.record(school)
    content:add(textNormal(getLocalizedString('School')..': '..skill.name, CONTENT.School))
end

Tooltips.itemQuality = function(content, description)
    content:add(textNormal(getLocalizedString('Quality')..': '..Tooltips.formatOneDecimal(description.record.quality), CONTENT.Quality))
end

Tooltips.lock = function(content, description)
    if description.obj
        and Lockable.objectIsInstance(description.obj)
        and Lockable.getLockLevel(description.obj) ~= 0 then
        local text = getLocalizedString('Unlocked')
        if Lockable.isLocked(description.obj) then
            text = getLocalizedString('LockLevel')..': '..tostring(Lockable.getLockLevel(description.obj))
        end
        content:add(textNormal(text, CONTENT.Lock))
    end
end

Tooltips.trap = function(content, description)
    if description.obj
        and Lockable.objectIsInstance(description.obj)
        and Lockable.getTrapSpell(description.obj) then
        content:add(textNormal(getLocalizedString('Trapped'), CONTENT.Trap))
    end
end

Tooltips.castCost = function(content, description)
    -- TODO: Compute cast cost for spells with the autocalc flag.
    local cost = description.record.cost
    content:add(textNormal(getLocalizedString('CastCost')..': '..tostring(cost)), CONTENT.CastCost)
end

Tooltips.teleport = function(content, description)
    if description.obj
        and Door.objectIsInstance(description.obj)
        and Door.isTeleport(description.obj) then
        local destCell = Door.destCell(description.obj)
        if destCell then
            content:add({
                type = ui.TYPE.Flex,
                name = CONTENT.Teleport,
                props = {
                    arrange = ui.ALIGNMENT.Center,
                },
                content = ui.content{
                    textNormal(getLocalizedString('To')),
                    textNormal(destCell.displayName),
                }
            })
        end
    end
end

Tooltips.formatMagnitude = function(mgef, aef)
    local displayType = Tooltips.getMagnitudeDisplayType(mgef)
    if displayType == magnitudeDisplayTypes.None then
        return ''
    end

    local text = ''
    local magnitude = math.floor(aef.magnitudeThisFrame)

    if displayType == magnitudeDisplayTypes.TimesInt then
        text = Tooltips.formatOneDecimal(magnitude / 10)
    else
        text = Tooltips.formatNoDecimal(magnitude)
        if displayType ~= magnitudeDisplayTypes.Percentage then
            text = text..' '
        end
    end

    local unit = ''
    if displayType == magnitudeDisplayTypes.TimesInt then
        unit = getLocalizedString('XTimesINT')
    elseif displayType == magnitudeDisplayTypes.Percentage then
        unit = getLocalizedString('Percent')
    elseif displayType == magnitudeDisplayTypes.Feet then
        unit = getLocalizedString('Feet')
    elseif displayType == magnitudeDisplayTypes.Level then
        unit = (magnitude > 1) and getLocalizedString('Levels') or getLocalizedString('Level')
    elseif displayType == magnitudeDisplayTypes.Points then
        unit = (magnitude > 1) and getLocalizedString('Points') or getLocalizedString('Point')
    end
    return text..unit
end

Tooltips.activeEffectToString = function(name, mgef, aef)
    local text = name
    if mgef.hasAttribute then
        local attribute = core.stats.Attribute.record(aef.affectedAttribute)
        text = text..' ('..attribute.name..')'
    elseif mgef.hasSkill then
        local skill = core.stats.Skill.record(aef.affectedSkill)
        text = text..' ('..skill.name..')'
    end
    -- TODO: Duration setting
    return text..': '..Tooltips.formatMagnitude(mgef, aef)
end

Tooltips.activeEffects = function(content, mgef)
    local activeEffects = ui.content{}
    for _, activeSpell in pairs(Actor.activeSpells(self.object)) do
        for _, activeEffect in pairs(activeSpell.effects) do
            if activeEffect.id == mgef.id then
                local text = Tooltips.activeEffectToString(activeSpell.name, mgef, activeEffect)
                activeEffects:add(textNormal(text))
            end
        end
    end
    content:add{
        type = ui.TYPE.Flex,
        name = CONTENT.ActiveEffects,
        props = {
            arrange = ui.ALIGNMENT.Start,
        },
        content = activeEffects,
    }
end

Tooltips.caption = function(content, caption)
    content:add(textParagraph(caption, CONTENT.Caption))
end

Tooltips.captionOneLine = function(content, caption)
    content:add(textNormal(caption, CONTENT.Caption))
end

Tooltips.mapMarkerNotes = function(content, notes)
    if notes then
        for _, note in ipairs(notes) do
            Tooltips.mapMarkerNote(content, note)
        end
    end
end

Tooltips.mapMarkerNoteText = function(text)
    local maxLength = 60
    local newlineIndex = string.find(text, '\n')
    maxLength = math.min(newlineIndex or maxLength, maxLength)
    if maxLength < #text then
        text = string.sub(text, 0, maxLength)..' ...'
    end
    return textNormal(text, 'map marker note text')
end

Tooltips.mapMarkerNoteBox = {
    type = ui.TYPE.Image,
    name = 'map marker note icon',
    props = {
        resource = resources.doorIcon,
        size = V2(8,8),
        color = util.color.rgb(1, 0.3, 0.3)
    },
}

Tooltips.mapMarkerNote = function(content, note)
    content:add{
        type = ui.TYPE.Flex,
        name = CONTENT.MapNote,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
            gap = constants.tooltipGap,
        },
        content = ui.content{
            Tooltips.mapMarkerNoteBox,
            Tooltips.mapMarkerNoteText(note),
        }
    }
end

Tooltips.banner = function(content, imagePath)
    content:add{
        template = I.MWUI.templates.box,
        name = CONTENT.Banner,
        content = ui.content{{
            type = ui.TYPE.Image,
            props = {
                resource = ui.texture{path = imagePath},
                size = V2(259, 133),
            },
        }},
    }
end

local spellTypeToString = {
    [core.magic.SPELL_TYPE.Ability] = getLocalizedString('Abilities'),
    [core.magic.SPELL_TYPE.Power] = getLocalizedString('Powers'),
    [core.magic.SPELL_TYPE.Spell] = getLocalizedString('Spells'),
}

Tooltips.simpleSpellList = function(content, list, header)
    if list and #list > 0 then
        local listContent = ui.content{}
        if header then
            listContent:add(textHeader(header))
        end
        for _, spell in ipairs(list) do
            listContent:add(textNormal(spell.name))
        end
        content:add(I.MWUI.templates.interval)
        content:add{
            type = ui.TYPE.Flex,
            name = CONTENT.SpellList,
            content = listContent,
            props = {
                arrange = ui.ALIGNMENT.Center,
            },
            external = {
                stretch = 1,
            },
        }
    end
end

Tooltips.birthSignSpellList = function(content, sign)
    local spellsByType = {}
    for K, V in pairs(sign.spells) do
        local spell = core.magic.spells.record(V)
        if spell then
            local list = spellsByType[spell.type] or {}
            list[#list + 1] = spell
            spellsByType[spell.type] = list
        end
    end
    for K, V in pairs(spellTypeToString) do
        Tooltips.simpleSpellList(content, spellsByType[K], V)
    end
end

Tooltips.defaultLayout = function(content, gap)
    return {
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Center,
            gap = gap,
        },
        content = content,
    }
end

Tooltips.alignLeftLayout = function(content, gap)
    return {
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Start,
            gap = gap,
        },
        content = content,
    }
end

Tooltips.activatorTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    if #content > 0 then
        return Tooltips.defaultLayout(content)
    end
end

Tooltips.appartusTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemQuality(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.armorTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)

    local armorRating = description.obj and I.Combat.getSkillAdjustedArmorRating(description.obj) or 0
    content:add(textNormal(getLocalizedString('ArmorRating')..': '..tostring(math.floor(armorRating)), CONTENT.ArmorRating))

    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.attributeTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.fullHeader(content, description.record.icon, description.record.name)
    Tooltips.description(content, description)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.skillTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}

    local governingAttribute = core.stats.Attribute.record(description.record.attribute)
    local governingAttributeText = getLocalizedString('GoverningAttribute')..': '..governingAttribute.name
    Tooltips.fullHeader(content, description.record.icon, description.record.name, governingAttributeText)
    Tooltips.description(content, description)
    if not tooltip.simplified then
        content:add(I.MWUI.templates.intervalWindow)
        Tooltips.skillProgress(content, description.id)
    end
    return Tooltips.alignLeftLayout(content)
end

Tooltips.magicEffectTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}

    local school =  core.stats.Skill.record(description.record.school or 'alteration')
    local schoolText = getLocalizedString('School')..': '..school.name
    Tooltips.fullHeader(content, description.record.icon, description.record.name, schoolText)
    Tooltips.description(content, description)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.bookTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description, true)
    return Tooltips.defaultLayout(content)
end

Tooltips.raceTooltip = function(tooltip)
    local race = types.NPC.races.record(tooltip.key)
    if race then
        local content = ui.content{}
        content:add(textHeader(race.name, CONTENT.Header))
        if race.description and #race.description > 0 then
            content:add(textParagraph(race.description, CONTENT.Description))
        end
        return Tooltips.defaultLayout(content)
    end
end

Tooltips.classTooltip = function(tooltip)
    local class = types.NPC.classes.record(tooltip.key)
    if class then
        local content = ui.content{}
        content:add(textHeader(class.name, CONTENT.Header))
        if class.description and #class.description > 0 then
            content:add(textParagraph(class.description, CONTENT.Description))
        end
        if class.specialization then
            content:add(textNormal(getLocalizedString('Specialization')..': '..class.specialization, CONTENT.Specialization))
        end
        return Tooltips.defaultLayout(content, constants.tooltipGap)
    end
end

Tooltips.clothingTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.containerTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.lock(content, description)
    Tooltips.trap(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.creatureTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.doorTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.teleport(content, description)
    Tooltips.lock(content, description)
    Tooltips.trap(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.ingredientTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.magicEffects(content, description.record.effects, true, true, true, maxIngredientEffects())
    return Tooltips.defaultLayout(content)
end

Tooltips.mapMarkerTooltip = function(tooltip)
    local content = ui.content{}
    Tooltips.captionOneLine(content, tooltip.caption)
    Tooltips.mapMarkerNotes(content, tooltip.notes)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.miscellaneousTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.npcTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.lightTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.lockpickTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.playerTooltip = function(tooltip)
    -- Default empty
end

Tooltips.potionTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.magicEffects(content, description.record.effects, true, false, false, maxPotionEffects())
    return Tooltips.defaultLayout(content)
end

Tooltips.probeTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.repairTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.staticTooltip = function(tooltip)
    -- Default empty
end

Tooltips.weaponTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)

    if not isAmmo[description.record.type] then
        content:add(textNormal(getLocalizedString('Type')..' '..weaponTypeToName[description.record.type], CONTENT.WeaponType))
    end
    if isMelee[description.record.type] then
        content:add(textNormal(damageRangeString(description.record, 'chop', getLocalizedString('Chop')), CONTENT.ChopDamage))
        content:add(textNormal(damageRangeString(description.record, 'slash', getLocalizedString('Slash')), CONTENT.SlashDamage))
        content:add(textNormal(damageRangeString(description.record, 'thrust', getLocalizedString('Thrust')), CONTENT.ThrustDamage))
    elseif isMarksman[description.record.type] then
        content:add(textNormal(damageRangeString(description.record, 'chop', getLocalizedString('Attack')), CONTENT.Damage))
    end

    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.activeEffectTooltip = function(tooltip)
    local mgef = core.magic.effects.record(tooltip.key)
    local content = ui.content{}
    Tooltips.effectHeader(content, mgef)
    Tooltips.activeEffects(content, mgef)
    return Tooltips.defaultLayout(content)
end

Tooltips.spellTooltip = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.school(content, description)
    if not tooltip.simplified then
        Tooltips.castCost(content, description)
    end
    Tooltips.magicEffects(content, description.record.effects)
    return Tooltips.defaultLayout(content)
end

Tooltips.captionTooltip = function(tooltip)
    if tooltip.caption then
        local content = ui.content{}
        content:add(textParagraph(tooltip.caption, CONTENT.Caption))
        return Tooltips.defaultLayout(content)
    end
end

Tooltips.captionOneLineTooltip = function(tooltip)
    if tooltip.caption then
        local content = ui.content{}
        content:add(textNormal(tooltip.caption, CONTENT.Caption))
        return Tooltips.defaultLayout(content)
    end
end

Tooltips.birthSignTooltip = function(tooltip)
    local sign = types.Player.birthSigns.record(tooltip.key)
    if not sign then return end

    local content = ui.content{}
    Tooltips.banner(content, sign.texture)
    content:add(I.MWUI.templates.interval)
    content:add(textHeader(sign.name, CONTENT.Header))
    content:add(textParagraph(sign.description, CONTENT.Description))

    Tooltips.birthSignSpellList(content, sign)

    return Tooltips.defaultLayout(content)
end

Tooltips.specializationTooltip = function(tooltip)
    if tooltip.key then
        local content = ui.content{}
        content:add(textHeader(getLocalizedString(tooltip.key), CONTENT.Header))
        local skillList1 = ui.content{}
        local skillList2 = ui.content{}
        for _, skill in pairs(core.stats.Skill.records) do
            if skill.specialization == tooltip.key then
                if #skillList1 > #skillList2 then
                    skillList2:add(textNormal(skill.name))
                else
                    skillList1:add(textNormal(skill.name))
                end
            end
        end

        -- In vanilla, the specialization tooltip appears as two equally wide columns
        -- with skills appearing in no particular order.
        local width = 340
        content:add{
            type = ui.TYPE.Container,
            name = CONTENT.SkillList,
            content = ui.content{
                {
                    template = centerFlex,
                    props = {
                        position = V2(width / 4, 0),
                        anchor = V2(0.5, 0),
                    },
                    content = skillList1,
                },
                {
                    template = centerFlex,
                    props = {
                        position = V2((width / 4) * 3, 0),
                        anchor = V2(0.5, 0),
                    },
                    content = skillList2,
                },
                {
                    -- Use a dummy widget to force the full width
                    type = ui.TYPE.Widget,
                    props = {
                        size = V2(width, 0),
                    },
                },
            },
        }

        return Tooltips.defaultLayout(content, constants.tooltipGap)
    end
end

local validStatKeys = {
    ['health'] = true,
    ['magicka'] = true,
    ['fatigue'] = true,
}

Tooltips.statTooltip = function(tooltip)
    if validStatKeys[tooltip.key] then
        local icon = {
            type = ui.TYPE.Image,
            name = 'Icon',
            props = {
                resource = resources[tooltip.key..'Icon'],
                size = V2(32, 32),
            }
        }
        local stat = types.Actor.stats.dynamic[tooltip.key](self.object)
        local statString = stat.base..' / '..stat.current
        local description = getLocalizedString(tooltip.key..'Description')
        local caption = textParagraph(description..'\n'..statString, CONTENT.Description)
        local content = ui.content{{
            type = ui.TYPE.Flex,
            name = CONTENT.Header,
            props = {
                horizontal = true,
                gap = constants.tooltipGap * 2,
            },
            content = ui.content{
                icon,
                caption,
            },
        }}
        return Tooltips.defaultLayout(content)
    end
end

Tooltips.attributeMultipliers = function(content)
    local multipliers = ui.content{}
    local increases = types.Actor.stats.level(self.object).skillIncreasesForAttribute
    local attributes = types.Actor.stats.attributes
    for _, v in pairs(core.stats.Attribute.records) do
        if attributes[v.id](self.object).base < 100 then
            local increase = increases[v.id]
            local multiplier = 1
            if increase >= 10 then
                multiplier = 5
            elseif increase >= 7 then
                multiplier = 4
            elseif increase >= 5 then
                multiplier = 3
            elseif increase >= 1 then
                multiplier = 2
            end
            if multiplier > 1 then
                multipliers:add(textNormal(v.name..' x'..tostring(multiplier)))
            end
        end
    end
    content:add{
        type = ui.TYPE.Flex,
        name = CONTENT.LevelAttributeIncreases,
        props = {
            arrange = ui.ALIGNMENT.Center,
        },
        content = multipliers,
    }
end

Tooltips.levelTooltip = function(tooltip)
    local content = ui.content{}
    content:add(textHeader(getLocalizedString('LevelProgress'), CONTENT.Header))
    local level = types.Actor.stats.level(self.object)
    local bar = Tooltips.progressBar(constants.healthColor, level.progress, 10)
    bar.name = CONTENT.ProgressBar
    content:add(bar)
    Tooltips.attributeMultipliers(content)

    return Tooltips.defaultLayout(content, constants.tooltipGap)
end

Tooltips.handToHandTooltip = function(tooltip)
    local resource = resources.handToHandNormal
    if types.NPC.isWerewolf(self.object) then
        resource = resources.handToHandWerewolf
    end
    local icon = {
        type = ui.TYPE.Image,
        name = 'Icon',
        props = {
            resource = resource,
            size = V2(32, 32),
        }
    }
    local content = ui.content{{
        type = ui.TYPE.Flex,
        name = CONTENT.Header,
        props = {
            horizontal = true,
            gap = constants.tooltipGap * 2,
            arrange = ui.ALIGNMENT.Center,
        },
        content = ui.content{
            icon,
            textNormal(getLocalizedString('SkillHandToHand')),
        },
    }}

    return Tooltips.defaultLayout(content)
end

Tooltips.factionTooltip = function(tooltip)
    if tooltip.key then
        local faction = core.factions.record(tooltip.key)
        local rankNumber = types.NPC.getFactionRank(self.object, tooltip.key)
        local isExpelled = types.NPC.isExpelled(self.object, tooltip.key)
        local rank = faction.ranks[rankNumber]
        local nextRank = faction.ranks[rankNumber + 1]
        local content = ui.content{}
        content:add(textHeader(faction.name, CONTENT.Header))

        if isExpelled then
            content:add(textNormal(getLocalizedString('EXPELLED'), CONTENT.EXPELLED))
            return Tooltips.alignLeftLayout(content)
        end

        if rank then
            content:add(textNormal(rank.name, CONTENT.FactionRank))
        end

        -- The rest of the tooltip is only included if not max rank
        if nextRank then
            -- Each section of the faction tooltip is separatet by an empty line

            -- Next rank
            content:add(textNormal('', CONTENT.EmptyLine))
            content:add(textHeader(getLocalizedString('NextRank')..': '..nextRank.name, CONTENT.FactionNextRank))
            local attributesText = ''
            for i, attributeId in ipairs(faction.attributes) do
                local attribute = core.stats.Attribute.record(attributeId)
                local requirement = nextRank.attributeValues[i]
                if i > 1 then
                    attributesText = attributesText..', '
                end
                attributesText = attributesText..attribute.name..': '..tostring(requirement)
            end
            content:add(textNormal(attributesText, CONTENT.FactionNextRankAttributes))

            -- Favorite skills
            content:add(textNormal('', CONTENT.EmptyLine))
            content:add(textHeader('FavoriteSkills', CONTENT.FactionFavoriteSkills))
            local skillsText = ''
            for i, skillId in ipairs(faction.skills) do
                local skill = core.stats.Skill.record(skillId)
                if i > 1 then
                    skillsText = skillsText..', '
                end
                skillsText = skillsText..skill.name
            end
            content:add(textParagraph(skillsText, CONTENT.FactionFavoriteSkillsList))

            -- Skill requirement
            content:add(textNormal('', CONTENT.EmptyLine))
            local textKey = (nextRank.favouredSkillValue > 0) and 'NextRankTwoSkills' or 'NextRankOneSkill'
            content:add(textNormal(l10nContext(textKey, {
                    primary = nextRank.primarySkillValue,
                    secondary = nextRank.favouredSkillValue,
                }), CONTENT.FactionNextRankSkills))
        end

        return Tooltips.alignLeftLayout(content)
    end
end

Tooltips.formatOneDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.1f", n):gsub("%.0$", "")
end

Tooltips.formatNoDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.0f", n)
end

Tooltips.recordDispatch = {
    [types.Activator] = Tooltips.activatorTooltip,
    [types.Apparatus] = Tooltips.appartusTooltip,
    [types.Armor] = Tooltips.armorTooltip,
    [types.Book] = Tooltips.bookTooltip,
    [types.Clothing] = Tooltips.clothingTooltip,
    [types.Container] = Tooltips.containerTooltip,
    [types.Creature] = Tooltips.creatureTooltip,
    [types.Door] = Tooltips.doorTooltip,
    [types.Ingredient] = Tooltips.ingredientTooltip,
    [types.Light] = Tooltips.lightTooltip,
    [types.Lockpick] = Tooltips.lockpickTooltip,
    [types.Miscellaneous] = Tooltips.miscellaneousTooltip,
    [types.NPC] = Tooltips.npcTooltip,
    [types.Player] = Tooltips.playerTooltip,
    [types.Potion] = Tooltips.potionTooltip,
    [types.Probe] = Tooltips.probeTooltip,
    [types.Repair] = Tooltips.repairTooltip,
    [types.Static] = Tooltips.staticTooltip,
    [types.Weapon] = Tooltips.weaponTooltip,
}

Tooltips.recordTooltip = function(tooltip)
    if not tooltip.key then return end
    for t, func in pairs(Tooltips.recordDispatch) do
        if t.record(tooltip.key) then
            return func(tooltip)
        end
    end
end

Tooltips.objectTooltip = function(tooltip)
    if not tooltip.object then return end
    local func = Tooltips.recordDispatch[tooltip.object.type]
    if func then
        return func(tooltip)
    end
end

Tooltips.dispatch = {
    [Tooltips.TYPE.ActiveSpellEffect] = Tooltips.activeEffectTooltip,
    [Tooltips.TYPE.Attribute] = Tooltips.attributeTooltip,
    [Tooltips.TYPE.BirthSign] = Tooltips.birthSignTooltip,
    [Tooltips.TYPE.CaptionOneLine] = Tooltips.captionOneLineTooltip,
    [Tooltips.TYPE.Caption] = Tooltips.captionTooltip,
    [Tooltips.TYPE.Class] = Tooltips.classTooltip,
    [Tooltips.TYPE.Faction] = Tooltips.factionTooltip,
    [Tooltips.TYPE.HandToHand] = Tooltips.handToHandTooltip,
    [Tooltips.TYPE.Level] = Tooltips.levelTooltip,
    [Tooltips.TYPE.MagicEffect] = Tooltips.magicEffectTooltip,
    [Tooltips.TYPE.MapMarker] = Tooltips.mapMarkerTooltip,
    [Tooltips.TYPE.Object] = Tooltips.objectTooltip,
    [Tooltips.TYPE.Race] = Tooltips.raceTooltip,
    [Tooltips.TYPE.Record] = Tooltips.recordTooltip,
    [Tooltips.TYPE.Skill] = Tooltips.skillTooltip,
    [Tooltips.TYPE.Specialization] = Tooltips.specializationTooltip,
    [Tooltips.TYPE.Spell] = Tooltips.spellTooltip,
    [Tooltips.TYPE.Stat] = Tooltips.statTooltip,
}

return Tooltips
