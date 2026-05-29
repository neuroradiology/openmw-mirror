local core = require('openmw.core')
local util = require('openmw.util')
local types = require('openmw.types')
local ui = require('openmw.ui')
local I = require('openmw.interfaces')
local utils = require('scripts.omw.mwui.util.utils')
local constants = require('scripts.omw.mwui.constants')

-- Short-hands
local Player = types.Player
local Actor = types.Actor
local Apparatus = types.Apparatus
local Potion = types.Potion
local Armor = types.Armor
local Book = types.Book
local Weapon = types.Weapon
local Clothing = types.Clothing
local Ingredient = types.Ingredient
local Lockable = types.Lockable
local Light = types.Light
local Miscellaneous = types.Miscellaneous
local Lockpick = types.Lockpick
local Repair = types.Repair
local Probe = types.Probe
local Item = types.Item
local V2 = util.vector2

local Tooltips = {}

local gmsts =
{
    'fCombatDistance',
}
local l10nContext = core.l10n('OMWEngine')
local localizedStrings =
{
    'Attack',
    'AttributeSpeed',
    'Charge',
    'Chop',
    'Condition',
    'feet',
    'Feet',
    'for',
    'ItemCastOnce',
    'ItemCastWhenStrikes',
    'ItemCastWhenUsed',
    'ItemCastConstant',
    'Level',
    'Levels',
    'OneHanded',
    'percent',
    'point',
    'points',
    'Quality',
    'Range',
    'second',
    'seconds',
    'Slash',
    'School',
    'Thrust',
    'To',
    'TwoHanded',
    'Type',
    'Uses',
    'Value',
    'Weight',
    'XTimesINT',
}
for _, s in ipairs(localizedStrings) do
    localizedStrings[s] = l10nContext(s)
end

local enchantmentTypeStrings = {
    [core.magic.ENCHANTMENT_TYPE.CastOnStrike] = localizedStrings.ItemCastWhenStrikes,
    [core.magic.ENCHANTMENT_TYPE.CastOnUse] = localizedStrings.ItemCastWhenUsed,
    [core.magic.ENCHANTMENT_TYPE.CastOnce] = localizedStrings.ItemCastOnce,
    [core.magic.ENCHANTMENT_TYPE.ConstantEffect] = localizedStrings.ItemCastConstant,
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

local weaponTypeToName = {}
for key,type in pairs(Weapon.TYPE) do
    local skill = weaponTypeToSkill[type]
    local s = skillToName[skill]
    if twoHanded[type] then
        s = s..', '..localizedStrings.TwoHanded
    end
    if oneHanded[type] then
        s = s..', '..localizedStrings.OneHanded
    end
    weaponTypeToName[type] = s
end


for _, gmst in ipairs(gmsts) do
    gmsts[gmst] = core.getGMST(gmst)
end

local function damageRangeString(record, type)
    local lowerCase = string.lower(type)
    local min = record[lowerCase..'MinDamage']
    local max = record[lowerCase..'MaxDamage']
    if min and max then
        return localizedStrings[type]..': '..tostring(min)..' - '..tostring(max)
    end
    return nil
end

local function hasHealth(description)
    if hasUses[description.type] then
        return localizedStrings.Uses, tostring(description.record.maxCondition)
    elseif description.type == Armor or (description.type == Weapon and not noHealth[description.record.type]) then
        return localizedStrings.Condition, tostring(description.record.health)
    end
    return nil, nil
end

local function textHeader(text)
    return {
        template = I.MWUI.templates.textHeader,
        props = {
            text = text,
            textAlignH = ui.ALIGNMENT.Center
        }
    }
end

local function textNormal(text)
    return {
        template = I.MWUI.templates.textNormal,
        props = {
            text = text,
            textAlignH = ui.ALIGNMENT.Center
        }
    }
end

Tooltips.effectDescription = function(content, effect)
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

    local effectString = mgef.name
    if mgef.hasMagnitude then
        effectString = effectString..' '
        local min = effect.magnitudeMin
        local max = effect.magnitudeMax
        if min ~= max then
            effectString = effectString..tostring(min)..' '..localizedStrings.To..' '
        end
        effectString = effectString..tostring(max)..' '
        if not mgefMagnitudeDisplayType[mgef.id] then
            -- Points
            if max == 1 then
                effectString = effectString..localizedStrings.point
            else
                effectString = effectString..localizedStrings.points
            end
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Feet then
            effectString = effectString..localizedStrings.feet
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Level then
            if max == 1 then
                effectString = effectString..localizedStrings.Level
            else
                effectString = effectString..localizedStrings.Levels
            end
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.Percentage then
            effectString = effectString..localizedStrings.percent
        elseif mgefMagnitudeDisplayType[mgef.id] == magnitudeDisplayTypes.TimesInt then
            effectString = effectString..localizedStrings.XTimesINT
        end
    end

    if mgef.hasDuration then
        effectString = effectString..' '..tostring(effect.duration)..' '
        if effect.duration == 1 then
            effectString = effectString..localizedStrings.second
        else
            effectString = effectString..localizedStrings.seconds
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

Tooltips.effectsDescription = function(content, effects)
    for _, effect in ipairs(effects) do
        Tooltips.effectDescription(content, effect)
    end
end

-- Much of the tail end is the same across many items
-- so it's less duplication to put it all in one function
Tooltips.commonItemDescription = function(content, description)
    content:insert(1, textHeader(description.record.name))
    content:insert(2, I.MWUI.templates.interval)

    local conditionString, maxConditionString = hasHealth(description)
    local minConditionString = maxConditionString
    if description.item then
        minConditionString = tostring(Item.itemData(description.item).condition)
    end
    if conditionString then
        content:add(textNormal(conditionString..': '..minConditionString..'/'..maxConditionString))
    end

    content:add(textNormal(localizedStrings.Weight..': '..Tooltips.formatOneDecimal(description.record.weight)))
    content:add(textNormal(localizedStrings.Value..': '..tostring(description.record.value)))

    if description.enchantment then
        local enchant = description.enchantment
        content:add(textNormal(enchantmentTypeStrings[enchant.type]))

        local effectLines = ui.content{}
        Tooltips.effectsDescription(effectLines, description.enchantment.effects)
        content:add{
            type = ui.TYPE.Flex,
            props = {
                arrange = ui.ALIGNMENT.Start,
            },
            content = effectLines,
        }

        -- TODO: Charge meter
        local chargeCurrent = enchant.charge
        local chargeMax = enchant.charge
        if chargeMax > 0 then
            if description.item then
                local itemData = Item.itemData(description.item)
                chargeCurrent = itemData.enchantmentCharge
            end
            local barWidth = 204
            local chargeText = localizedStrings.Charge
            local chargeBarText = Tooltips.formatNoDecimal(chargeCurrent)..'/'..Tooltips.formatNoDecimal(chargeMax)
            local chargeWidth = math.max(0, math.min(1, chargeCurrent / chargeMax)) * barWidth
            local chargeBar = {
                template = I.MWUI.templates.box,
                content = ui.content{{
                    type = ui.TYPE.Widget,
                    props = {
                        size = V2(204, 14),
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
                            size = V2(chargeWidth, 14),
                            resource = constants.menuBarGray,
                            color = constants.healthColor,
                        },
                    },
                    },
                }}
            }
            content:add{
                type = ui.TYPE.Flex,
                props = {
                    horizontal = true,
                },
                content = ui.content{
                    textNormal(chargeText),
                    I.MWUI.templates.interval,
                    chargeBar,
                }
            }
        end
    end

    local soul = nil
    if description.item then
        soul = Item.itemData(description.item).soul
        if soul then
            -- TODO
        end
    end
end

Tooltips.weaponDescription = function(content, description)
    if not isAmmo[description.record.type] then
        content:add(textNormal(localizedStrings.Type..' '..weaponTypeToName[description.record.type]))
    end
    if isMelee[description.record.type] then
        content:add(textNormal(damageRangeString(description.record, 'Chop')))
        content:add(textNormal(damageRangeString(description.record, 'Slash')))
        content:add(textNormal(damageRangeString(description.record, 'Thrust')))
    end
end

Tooltips.armorDescription = function(content, description)
end

Tooltips.clothingDescription = function(content, description)
end

Tooltips.potionDescription = function(content, description)
end

Tooltips.ingredientDescription = function(content, description)
end

Tooltips.apparatusDescription = function(content, description)
end

Tooltips.bookDescription = function(content, description)
end

Tooltips.lightDescription = function(content, description)
end

Tooltips.miscellaneousDescription = function(content, description)
end

Tooltips.lockpickDescription = function(content, description)
end

Tooltips.repairDescription = function(content, description)
end

Tooltips.probeDescription = function(content, description)
end

local itemDescriptionDispatch =
{
    [Weapon] = Tooltips.weaponDescription,
    [Armor] = Tooltips.armorDescription,
    [Clothing] = Tooltips.clothingDescription,
    [Potion] = Tooltips.potionDescription,
    [Ingredient] = Tooltips.ingredientDescription,
    [Apparatus] = Tooltips.apparatusDescription,
    [Book] = Tooltips.bookDescription,
    [Light] = Tooltips.lightDescription,
    [Miscellaneous] = Tooltips.miscellaneousDescription,
    [Lockpick] = Tooltips.lockpickDescription,
    [Repair] = Tooltips.repairDescription,
    [Probe] = Tooltips.probeDescription
}

Tooltips.itemTooltip = function(itemOrId)
    local description = utils.describe(itemOrId)
    local content = ui.content{}
    itemDescriptionDispatch[description.type](content, description)
    Tooltips.commonItemDescription(content, description)

    local centerAligned = {
        type = ui.TYPE.Flex,
        props = {
            relativeSize = util.vector2(1, 0),
            arrange = ui.ALIGNMENT.Center,
        },
        content = content,
    }

    return ui.create{
        template = I.MWUI.templates.boxSolid,
        content = ui.content{{
            template = I.MWUI.templates.paddingTooltip,
            content = ui.content{centerAligned},
        }},
        props = {},
        layer = 'Popup',
    }
end

Tooltips.spellTooltip = function(id)
    local description = utils.describe(id)
    local record = description.record
    local content = ui.content{}

    -- TODO: Placeholder until the spellcast dehardcoding mr merges more spell info
    -- This will be right for most spells but not all
    local school = record.effects[1].effect.school
    local skill = core.stats.Skill.record(school)
    content:add(textHeader(record.name))
    content:add(I.MWUI.templates.interval)
    content:add(textNormal(localizedStrings.School..': '..skill.name))

    local centerAligned = {
        type = ui.TYPE.Flex,
        props = {
            relativeSize = util.vector2(1, 0),
            arrange = ui.ALIGNMENT.Center,
        },
        content = content,
    }

    local effectLines = ui.content{}
    Tooltips.effectsDescription(effectLines, record.effects)
    centerAligned.content:add{
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Start,
        },
        content = effectLines,
    }

    return ui.create{
        template = I.MWUI.templates.boxSolid,
        content = ui.content{{
            template = I.MWUI.templates.paddingThick,
            content = ui.content{centerAligned},
        }},
        props = {},
        layer = 'Popup',
    }
end

local tooltipDispatch =
{
    [types.Weapon] = Tooltips.itemTooltip,
    [types.Armor] = Tooltips.itemTooltip,
    [types.Clothing] = Tooltips.itemTooltip,
    [types.Potion] = Tooltips.itemTooltip,
    [types.Ingredient] = Tooltips.itemTooltip,
    [types.Apparatus] = Tooltips.itemTooltip,
    [types.Book] = Tooltips.itemTooltip,
    [types.Light] = Tooltips.itemTooltip,
    [types.Miscellaneous] = Tooltips.itemTooltip,
    [types.Lockpick] = Tooltips.itemTooltip,
    [types.Repair] = Tooltips.itemTooltip,
    [types.Probe] = Tooltips.itemTooltip,
    [core.magic.spells] = Tooltips.spellTooltip,
}

Tooltips.autoTooltip = function(objOrId)
    if type(objOrId) == 'string' then
        for type, dispatch in pairs(tooltipDispatch) do
            if type.records[objOrId] then
                return dispatch(objOrId)
            end
        end
    else
        if tooltipDispatch[objOrId.type] then
            return tooltipDispatch[objOrId.type](objOrId)
        end
    end
    print('Warning: tooltips not implemented for '..tostring(objOrId))
end

Tooltips.formatOneDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.1f", n):gsub("%.0$", "")
end

Tooltips.formatNoDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.0f", n)
end

return Tooltips
