local content = require('openmw.content')

local FIXED_MAG = 20
local LONG_DURATION = 60

local function spell(id, effectId, magnitude)
    return {
        name = id,
        type = 0,
        cost = 10,
        effects = {{
            id = effectId,
            range = 0,
            magnitudeMin = magnitude,
            magnitudeMax = magnitude,
            duration = LONG_DURATION,
        }},
    }
end

local function ability(id, effectId, magnitude)
    return {
        name = id,
        type = 1,
        cost = 0,
        effects = {{
            id = effectId,
            range = 0,
            magnitudeMin = magnitude,
            magnitudeMax = magnitude,
            duration = 0,
        }},
    }
end

return {
    engineHandlers = {
        onContentFilesLoaded = function()
            for _, prefix in ipairs({ 'damage', 'drain', 'restore', 'fortify' }) do
                local id = 'omwtest_' .. prefix .. '_health'
                content.spells.records[id] = spell(id, prefix .. 'health', FIXED_MAG)
            end

            content.spells.records['omwtest_pin_reflect']    = ability('omwtest_pin_reflect',    'reflect',         100)
            content.spells.records['omwtest_pin_absorb']     = ability('omwtest_pin_absorb',     'spellabsorption', 100)
            content.spells.records['omwtest_pin_resist50']   = ability('omwtest_pin_resist50',   'resistmagicka',    50)
            content.spells.records['omwtest_pin_resist100']  = ability('omwtest_pin_resist100',  'resistmagicka',   100)

            content.magicEffects.records.executionersstrike = {
                template = content.magicEffects.records.damagehealth,
                name = "Executioner's Strike",
            }
            content.spells.records['omwtest_executioners_strike'] =
                spell('omwtest_executioners_strike', 'executionersstrike', FIXED_MAG)
        end,
    },
}
