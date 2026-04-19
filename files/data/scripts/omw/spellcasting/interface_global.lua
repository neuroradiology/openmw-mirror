local util = require('openmw.util')
local I = require('openmw.interfaces')

return {
    interfaceName = 'SpellCasting',
    interface = {
        version = 0,
        breakInvisibility = function(actor) end,
        explodeSpell = function(spellcast, options) end,
        getCostCharge = function(itemOrId, actor) return nil end,
        getCostMagicka = function(id, actor) return nil end,
        getCostFatigue = function(id, actor) return nil end,
        getCostItem = function(id) return nil end,
        getCostHealth = function(id) return nil end,
        getItemCharge = function(item) return 0 end,
        getSchool = function(id, actor) return 'Alteration' end,
        inflict = function(spellcast, target, range) end,
        formulas = {
            calculateBaseEnchantmentCastCost = function(record) return 0 end,
            calculateBaseCastCost = function(record, isEnchantment) return 0 end,
            calculateEffectCost = function(effect, isEnchantment, isSpellCreation) end,
            calculateProjectileDiffuseColour = function(effects) return util.vector4(0,0,0,0) end,
            calculateProjectileSpeed = function(effects, actor) return 0 end,
            calculateSpellBaseChanceAndSchool = function(spellRecord, caster) return 0, 'Alteration' end,
            calculateSpellSuccessChance = function(spellRecord, caster) return 0 end,
            calculateTotalEffectCost = function(effects, isEnchantment, isSpellCreation) return 0 end,
        },

        utils = {
            filterByIndex = function(enams, filter) return {} end,
            getEffectsByRange = function(effects, range) return {} end,
            getFailureSound = function(id, actor) return 'Spell Failure Alteration' end,
            getMagicRecord = function(id) return nil end,
            playMagicEffects = function(target, type, effects) end,
            isPower = function(id) return false end,
            playCastingEffects = function(record, target) end,
            getProjectileParams = function(effects, actor) return {} end,
        },
    },

    eventHandlers = {
        ExplodeSpell = function(data)
            I.SpellCasting.explodeSpell(data.spellcast, data.options)
        end,
    },
}
