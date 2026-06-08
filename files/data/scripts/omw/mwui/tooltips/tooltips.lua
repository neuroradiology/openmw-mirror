local core = require('openmw.core')
local auxUi = require('openmw_aux.ui')
local util = require('openmw.util')
local types = require('openmw.types')
local ui = require('openmw.ui')
local self = require('openmw.self')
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

Tooltips.CONTENT =
{
    MagicEffects = 'MagicEffects',
    ActiveEffects = 'ActiveEffects',
    CastCost = 'CastCost',
    ChargeMeter = 'ChargeMeter',
    Header = 'Header',
    Description = 'Description',
    Weight = 'Weight',
    Value = 'Value',
    Condition = 'Condition',
    EnchantmentType = 'EnchantmentType',
    School = 'School',
    Quality = 'Quality',
    Lock = 'Lock',
    Trap = 'Trap',
    Teleport = 'Teleport',
    ArmorRating = 'ArmorRating',
    WeaponType = 'WeaponType',
    Damage = 'Damage',
    ChopDamage = 'ChopDamage',
    SlashDamage = 'SlashDamage',
    ThrustDamage = 'ThrustDamage',
    SkillProgress = 'SkillProgress',
    Caption = 'Caption',
    MapNote = 'MapNote',
}

Tooltips.TYPE =
{
    Object = 'Object',
    Record = 'Record',
    Spell = 'Spell',
    MagicEffect = 'MagicEffect',
    Attribute = 'Attribute',
    Skill = 'Skill',
    Stat = 'Stat',
    Specialization = 'Specialization',
    ActiveSpellEffect = 'ActiveSpellEffect',
    MapMarker = 'MapMarker',
    Generic = 'Generic',
    None = 'None',
}

local gmsts =
{
    'fCombatDistance',
    'fWortChanceValue',
}
local l10nContext = core.l10n('OMWEngine')
local localizedStrings =
{
    'Light',
    'Medium',
    'Heavy',
    'ArmorRating',
    'Attack',
    'AttributeSpeed',
    'CastCost',
    'Charge',
    'Chop',
    'Condition',
    'feet',
    'Feet',
    'for',
    'GoverningAttribute',
    'ItemCastOnce',
    'ItemCastWhenStrikes',
    'ItemCastWhenUsed',
    'ItemCastConstant',
    'LevelProgress',
    'Level',
    'Levels',
    'LockLevel',
    'On', --
    'OneHanded',
    'percent',
    'Percent',
    'point',
    'points',
    'Point',
    'Points',
    'Quality',
    'Range',
    'RangeSelf',
    'RangeTarget',
    'RangeTouch',
    'second',
    'seconds',
    'SkillMaxed',
    'SkillProgress',
    'Slash',
    'School',
    'Thrust',
    'To',
    'Trapped',
    'TwoHanded',
    'Type',
    'Unlocked',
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

Tooltips.getMagnitudeDisplayType = function(mgef)
    return mgefMagnitudeDisplayType[mgef.id] or magnitudeDisplayTypes.Points
end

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
                -- TODO: Respect the RebalanceSoulGemValues option
                -- It's an engine setting so we can't read it from lua...
                value = (record.value or 0) * soul.soulValue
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
        return localizedStrings.Uses, tostring(description.record.maxCondition)
    elseif description.type == Armor or (description.type == Weapon and not noHealth[description.record.type]) then
        return localizedStrings.Condition, tostring(description.record.health)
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

    if mgef.hasDuration and not noDuration then
        effectString = effectString..' '..tostring(effect.duration)..' '
        if effect.duration == 1 then
            effectString = effectString..localizedStrings.second
        else
            effectString = effectString..localizedStrings.seconds
        end
    end

    if not noTarget then
        effectString = effectString..' '..localizedStrings.On..' '
        if effect.range == core.magic.RANGE.Self then
            effectString = effectString..localizedStrings.RangeSelf
        elseif effect.range == core.magic.RANGE.Target then
            effectString = effectString..localizedStrings.RangeTarget
        elseif effect.range == core.magic.RANGE.Touch then
            effectString = effectString..localizedStrings.RangeTouch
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
        name = Tooltips.CONTENT.MagicEffects,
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
    local chargeText = localizedStrings.Charge
    local chargeBarText = Tooltips.formatNoDecimal(current)..'/'..Tooltips.formatNoDecimal(max)
    local chargeWidth = math.max(0, math.min(1, current / max)) * barWidth
    return {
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
        local chargeText = localizedStrings.Charge
        content:add{
            type = ui.TYPE.Flex,
            name = Tooltips.CONTENT.ChargeMeter,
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
            name = 'Icon',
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
        name = Tooltips.CONTENT.Header,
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
        name = 'Icon',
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
        name = Tooltips.CONTENT.Header,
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
            textNormal(localizedStrings.GoverningAttribute..': '..governingAttribute.name, 'GoverningAttribute'),
        }
    }

    content:insert(1, {
        type = ui.TYPE.Flex,
        name = Tooltips.CONTENT.Header,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
        },
        content = header
    })
    content:insert(2, I.MWUI.templates.intervalWindow)
end

Tooltips.description = function(content, description)
    content:add(textParagraph(description.record.description, Tooltips.CONTENT.Description))
end

Tooltips.skillProgress = function(content, skillId)
    local skill = NPC.stats.skills[string.lower(skillId)](self.object)
    local current = skill.progress * 100
    local bar = Tooltips.progressBar(constants.healthColor, current, 100)
    content:add{
        type = ui.TYPE.Flex,
        name = Tooltips.CONTENT.SkillProgress,
        props = {
            arrange = ui.ALIGNMENT.Center,
        },
        external = {
            stretch = 1,
        },
        content = ui.content{
            textHeader(localizedStrings.SkillProgress),
            I.MWUI.templates.intervalWindow,
            bar,
        },
    }
end

Tooltips.itemWeight = function(content, description)
    local text = localizedStrings.Weight..': '..Tooltips.formatOneDecimal(description.record.weight)
    if description.obj and Armor.objectIsInstance(description.obj) then
        local armorSkill = I.Combat.getArmorSkill(description.obj)
        local weightClass = core.stats.Skill.record(armorSkill).name
        if armorSkill == 'lightarmor' then
            weightClass = localizedStrings.Light
        elseif armorSkill == 'mediumarmor' then
            weightClass = localizedStrings.Medium
        elseif armorSkill == 'heavyarmor' then
            weightClass = localizedStrings.Heavy
        end
        text = text..' ('..weightClass..')'
    end
    content:add(textNormal(text, Tooltips.CONTENT.Weight))
end

Tooltips.itemValue = function(content, description)
    content:add(textNormal(localizedStrings.Value..': '..tostring(description.value)), Tooltips.CONTENT.Value)
end

Tooltips.itemCondition = function(content, description)
    local conditionString, maxConditionString = hasHealth(description)
    local minConditionString = maxConditionString
    if description.obj then
        minConditionString = tostring(Item.itemData(description.obj).condition)
    end
    if conditionString then
        content:add(textNormal(conditionString..': '..minConditionString..'/'..maxConditionString, Tooltips.CONTENT.Condition))
    end
end

Tooltips.enchantment = function(content, description, noCharge)
    if description.enchantment then
        local enchant = description.enchantment
        content:add(textNormal(enchantmentTypeStrings[enchant.type], Tooltips.CONTENT.EnchantmentType))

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
    content:add(textNormal(localizedStrings.School..': '..skill.name, Tooltips.CONTENT.School))
end

Tooltips.itemQuality = function(content, description)
    content:add(textNormal(localizedStrings.Quality..': '..Tooltips.formatOneDecimal(description.record.quality), Tooltips.CONTENT.Quality))
end

Tooltips.lock = function(content, description)
    if description.obj
        and Lockable.objectIsInstance(description.obj)
        and Lockable.getLockLevel(description.obj) ~= 0 then
        local text = localizedStrings.Unlocked
        if Lockable.isLocked(description.obj) then
            text = localizedStrings.LockLevel..': '..tostring(Lockable.getLockLevel(description.obj))
        end
        content:add(textNormal(text, Tooltips.CONTENT.Lock))
    end
end

Tooltips.trap = function(content, description)
    if description.obj
        and Lockable.objectIsInstance(description.obj)
        and Lockable.getTrapSpell(description.obj) then
        content:add(textNormal(localizedStrings.Trapped, Tooltips.CONTENT.Trap))
    end
end

Tooltips.castCost = function(content, description)
    -- TODO: Compute cast cost for spells with the autocalc flag.
    local cost = description.record.cost
    content:add(textNormal(localizedStrings.CastCost..': '..tostring(cost)), Tooltips.CONTENT.CastCost)
end

Tooltips.teleport = function(content, description)
    if description.obj
        and Door.objectIsInstance(description.obj)
        and Door.isTeleport(description.obj) then
        local destCell = Door.destCell(description.obj)
        if destCell then
            content:add({
                type = ui.TYPE.Flex,
                name = Tooltips.CONTENT.Teleport,
                props = {
                    arrange = ui.ALIGNMENT.Center,
                },
                content = ui.content{
                    textNormal(localizedStrings.To),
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
        unit = localizedStrings.XTimesINT
    elseif displayType == magnitudeDisplayTypes.Percentage then
        unit = localizedStrings.Percent
    elseif displayType == magnitudeDisplayTypes.Feet then
        unit = localizedStrings.Feet
    elseif displayType == magnitudeDisplayTypes.Level then
        unit = (magnitude > 1) and localizedStrings.Levels or localizedStrings.Level
    elseif displayType == magnitudeDisplayTypes.Points then
        unit = (magnitude > 1) and localizedStrings.Points or localizedStrings.Point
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
        name = Tooltips.CONTENT.ActiveEffects,
        props = {
            arrange = ui.ALIGNMENT.Start,
        },
        content = activeEffects,
    }
end

Tooltips.caption = function(content, caption)
    content:add(textParagraph(caption, Tooltips.CONTENT.Caption))
end

Tooltips.captionOneLine = function(content, caption)
    content:add(textNormal(caption, Tooltips.CONTENT.Caption))
end

Tooltips.mapMarkerNotes = function(content, notes)
    if notes then
        for _, note in ipairs(notes) do
            Tooltips.mapMarkerNote(content, note)
        end
    end
end

Tooltips.mapMarkerNoteBox = {
    type = ui.TYPE.Image,
    props = {
        resource = ui.texture{path = 'textures/door_icon.dds', size = V2(8,8)},
        size = V2(8,8),
        color = util.color.rgb(1, 0.3, 0.3)
    },
}

Tooltips.mapMarkerNote = function(content, note)
    content:add{
        type = ui.TYPE.Flex,
        name = Tooltips.CONTENT.MapNote,
        props = {
            horizontal = true,
            arrange = ui.ALIGNMENT.Center,
            gap = constants.tooltipHorizontalGap,
        },
        content = ui.content{
            Tooltips.mapMarkerNoteBox,
            textNormal(note),
        }
    }
end

Tooltips.defaultLayout = function(content)
    return {
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Center,
        },
        content = content,
    }
end

Tooltips.alignLeftLayout = function(content)
    return {
        type = ui.TYPE.Flex,
        props = {
            arrange = ui.ALIGNMENT.Start,
        },
        content = content,
    }
end

Tooltips.activatorDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.apparatusDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemQuality(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.armorDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)

    local armorRating = description.obj and I.Combat.getSkillAdjustedArmorRating(description.obj) or 0
    content:add(textNormal(localizedStrings.ArmorRating..': '..tostring(math.floor(armorRating)), Tooltips.CONTENT.ArmorRating))

    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.attributeDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.fullHeader(content, description.record.icon, description.record.name)
    Tooltips.description(content, description)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.skillDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}

    local governingAttribute = core.stats.Attribute.record(description.record.attribute)
    local governingAttributeText = localizedStrings.GoverningAttribute..': '..governingAttribute.name
    Tooltips.fullHeader(content, description.record.icon, description.record.name, governingAttributeText)
    Tooltips.description(content, description)
    if not tooltip.simplified then
        content:add(I.MWUI.templates.intervalWindow)
        Tooltips.skillProgress(content, description.id)
    end
    return Tooltips.alignLeftLayout(content)
end

Tooltips.magicEffectDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}

    local school =  core.stats.Skill.record(description.record.school or 'alteration')
    local schoolText = localizedStrings.School..': '..school.name
    Tooltips.fullHeader(content, description.record.icon, description.record.name, schoolText)
    Tooltips.description(content, description)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.bookDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description, true)
    return Tooltips.defaultLayout(content)
end

Tooltips.clothingDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.containerDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.lock(content, description)
    Tooltips.trap(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.creatureDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.doorDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.teleport(content, description)
    Tooltips.lock(content, description)
    Tooltips.trap(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.ingredientDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.magicEffects(content, description.record.effects, true, true, true, maxIngredientEffects())
    return Tooltips.defaultLayout(content)
end

Tooltips.mapMarkerDescription = function(tooltip)
    local content = ui.content{}
    Tooltips.captionOneLine(content, tooltip.caption)
    Tooltips.mapMarkerNotes(content, tooltip.notes)
    return Tooltips.alignLeftLayout(content)
end

Tooltips.miscellaneousDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.npcDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.lightDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.lockpickDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.playerDescription = function(tooltip)
    -- Default empty
end

Tooltips.potionDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.magicEffects(content, description.record.effects, true, false, false, maxPotionEffects())
    return Tooltips.defaultLayout(content)
end

Tooltips.probeDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.repairDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)
    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.staticDescription = function(tooltip)
    -- Default empty
end

Tooltips.weaponDescription = function(tooltip)
    local description = describe(tooltip)
    local content = ui.content{}
    Tooltips.header(content, description)

    if not isAmmo[description.record.type] then
        content:add(textNormal(localizedStrings.Type..' '..weaponTypeToName[description.record.type], Tooltips.CONTENT.WeaponType))
    end
    if isMelee[description.record.type] then
        content:add(textNormal(damageRangeString(description.record, 'chop', localizedStrings.Chop), Tooltips.CONTENT.ChopDamage))
        content:add(textNormal(damageRangeString(description.record, 'slash', localizedStrings.Slash), Tooltips.CONTENT.SlashDamage))
        content:add(textNormal(damageRangeString(description.record, 'thrust', localizedStrings.Thrust), Tooltips.CONTENT.ThrustDamage))
    elseif isMarksman[description.record.type] then
        content:add(textNormal(damageRangeString(description.record, 'chop', localizedStrings.Attack), Tooltips.CONTENT.Damage))
    end

    Tooltips.itemCondition(content, description)
    Tooltips.itemWeight(content, description)
    Tooltips.itemValue(content, description)
    Tooltips.enchantment(content, description)
    return Tooltips.defaultLayout(content)
end

Tooltips.activeEffectDescription = function(tooltip)
    local mgef = core.magic.effects.record(tooltip.key)
    local content = ui.content{}
    Tooltips.effectHeader(content, mgef)
    Tooltips.activeEffects(content, mgef)
    return Tooltips.defaultLayout(content)
end

Tooltips.spellDescription = function(tooltip)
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

Tooltips.formatOneDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.1f", n):gsub("%.0$", "")
end

Tooltips.formatNoDecimal = function(n)
    -- Format with 1 decimal and then remove trailing .0
    return string.format("%.0f", n)
end

Tooltips.recordDispatch = {
    [types.Activator] = Tooltips.activatorDescription,
    [types.Apparatus] = Tooltips.apparatusDescription,
    [types.Armor] = Tooltips.armorDescription,
    [types.Book] = Tooltips.bookDescription,
    [types.Clothing] = Tooltips.clothingDescription,
    [types.Container] = Tooltips.containerDescription,
    [types.Creature] = Tooltips.creatureDescription,
    [types.Door] = Tooltips.doorDescription,
    [types.Ingredient] = Tooltips.ingredientDescription,
    [types.Light] = Tooltips.lightDescription,
    [types.Lockpick] = Tooltips.lockpickDescription,
    [types.Miscellaneous] = Tooltips.miscellaneousDescription,
    [types.NPC] = Tooltips.npcDescription,
    [types.Player] = Tooltips.playerDescription,
    [types.Potion] = Tooltips.potionDescription,
    [types.Probe] = Tooltips.probeDescription,
    [types.Repair] = Tooltips.repairDescription,
    [types.Static] = Tooltips.staticDescription,
    [types.Weapon] = Tooltips.weaponDescription,
}

Tooltips.recordDescription = function(tooltip)
    if not tooltip.key then return end
    for t, func in pairs(Tooltips.recordDispatch) do
        if t.record(tooltip.key) then
            return func(tooltip)
        end
    end
end

Tooltips.objectDescription = function(tooltip)
    if not tooltip.object then return end
    local func = Tooltips.recordDispatch[tooltip.object.type]
    if func then
        return func(tooltip)
    end
end

Tooltips.dispatch = {
    [Tooltips.TYPE.Object] = Tooltips.objectDescription,
    [Tooltips.TYPE.Record] = Tooltips.recordDescription,
    [Tooltips.TYPE.ActiveSpellEffect] = Tooltips.activeEffectDescription,
    [Tooltips.TYPE.Spell] = Tooltips.spellDescription,
    [Tooltips.TYPE.MagicEffect] = Tooltips.magicEffectDescription,
    [Tooltips.TYPE.Attribute] = Tooltips.attributeDescription,
    [Tooltips.TYPE.Skill] = Tooltips.skillDescription,
    [Tooltips.TYPE.MapMarker] = Tooltips.mapMarkerDescription,
}

return Tooltips
