local animation = require 'openmw.animation'
local core = require 'openmw.core'
local self = require 'openmw.self'
local types = require 'openmw.types'

local DynamicStats = self.type.stats.dynamic
local dynamicStats = {}
dynamicStats.health = DynamicStats.health(self)
dynamicStats.magicka = DynamicStats.magicka(self)
dynamicStats.fatigue = DynamicStats.fatigue(self)

local function playEffects(actor, effectRecord, playNonLooping)
    if playNonLooping then
        if effectRecord.hitSound ~= '' then
            core.sound.playSound3d(effectRecord.hitSound, actor)
        else
            local magicSkill = effectRecord.school
            local magicSchool = core.stats.Skill.records[magicSkill].school
            local hitSound = magicSchool.hitSound
            core.sound.playSound3D(hitSound, actor)
        end
    end

    local castStatic = effectRecord.hitStatic ~= '' and effectRecord.hitStatic or 'vfx_defaulthit'

    local staticModel = types.Static.records[castStatic].model
    if staticModel == '' then return end

    local loop = effectRecord.continuousVfx
    if playNonLooping or loop then
        animation.addVfx(
            actor,
            staticModel,
            { loop = loop, vfxId = effectRecord.id .. 'Effect', particleTextureOverride = effectRecord.particle }
        )
    end
end

local function applyLoopingParticles(actor)
    local activeVfx = {}

    local activeSpells = actor.type.activeSpells(actor)
    for _, spell in pairs(activeSpells) do
        for _, effect in ipairs(spell.effects) do
            local effectId = effect.id
            if activeVfx[effectId] then goto CONTINUE end

            local effectRecord = core.magic.effects.records[effectId]
            if not effectRecord.continuousVfx then goto CONTINUE end
            playEffects(actor, effectRecord, false)
            activeVfx[effectId] = true

            ::CONTINUE::
        end
    end
end

return {
    eventHandlers = {
        RestRestore = function(restored)
            for restoredStat, restoredValue in pairs(restored) do
                assert(dynamicStats[restoredStat], 'Stat ' .. restoredStat .. ' does not exist in dynamicStats!')
                dynamicStats[restoredStat].current = dynamicStats[restoredStat].current + restoredValue
            end
        end,
        OMWUpdateMagicEffects = function(data)
            if self.type.isDead(self) then
                self.type._adjustMagicEffects(self, data.duration)
            end

            if not self:isActive() or not self.type.isInActorsProcessingRange(self) then return end

            self.type._adjustMagicEffects(self, 0.0)
            self.type._adjustMagicEffects(self, data.duration)

            if not animation.hasAnimation(self) then return end
            animation.removeAllVfx(self)
            applyLoopingParticles(self)
        end,
    }
}
