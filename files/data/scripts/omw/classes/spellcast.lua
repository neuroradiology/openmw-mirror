local core = require('openmw.core')
local types = require('openmw.types')
local animation = require('openmw.animation')
local util = require('openmw.util')
local I = require('openmw.interfaces')
local Actor = types.Actor
local selfObj = require('openmw.self')

local Spellcast = {
    classname = 'Spellcast'
}
Spellcast.__index = Spellcast

function Spellcast:new()
    local o = {}
    setmetatable(o, self)
    return o
end

function Spellcast:create(objOrId)
    local cast = self:new()
    if type(objOrId) == 'table' and objOrId.classname == 'Spell' then
        -- Already a spell object
        cast.spell = objOrId
    else
        cast.spell = I.Classes.Spell:create(objOrId)
    end
    if not cast.spell then
        print('Warning: Cannot create Spellcast from invalid source: '..tostring(objOrId))
        return nil
    end

    cast.breakInvisibility = true
    cast.busyState = 'casting'
    cast.projectile = cast.spell:getProjectileParams()

    return cast
end

function Spellcast:enableAnimation(anim)
    if anim and anim.classname == 'Animation' then
        self.animation = anim
    else
        local range =  self.spell:getEffects()[1].range
        if range == core.magic.RANGE.Touch then
            range = 'touch'
        elseif range == core.magic.RANGE.Target then
            range = 'target'
        else
            range = 'self'
        end
        local params = {
            startKey = range..' start',
            stopKey = range..' stop',
            releasekey = range..' release',
            priority = I.Classes.Animation.DefaultWeaponPriority,
        }
        if not animation.getTextKeyTime(selfObj, 'spellcast: '..params.startKey)
            or not animation.getTextKeyTime(selfObj, 'spellcast: '..params.stopKey)
            then
            params.startKey = 'start'
            params.stopKey = 'stop'
        end
        self.animation = I.Classes.Animation:create('spellcast', params)
    end
end

function Spellcast:disableAnimation()
    cast.animation = nil
end

function Spellcast:applyPower()
    -- If the spell is a power, check if it has already been used
    if self.spell:isPower() then
        if not I.SpellCasting.canUsePower(self.spell.id) then
            selfObj:sendEvent('SpellcastFailed', { message = '#{sPowerAlreadyUsed}', spell = self.spell:save()})
            return false
        else
            I.SpellCasting.usePower(self.spell.id)
        end
    end
    return true
end

function Spellcast:rollChance()
    local chance = self.spell:getChance(selfObj)
    if chance then
        return util.randIntUniform(0, 100) < chance
    end

    return true
end

function Spellcast:applyCosts()
    if self.godMode then return true end

    local spell = self.spell
    local costCharge = spell:getCostCharge(selfObj)
    local costMagicka = spell:getCostMagicka(selfObj)
    local costFatigue = spell:getCostFatigue(selfObj)
    local costItem = spell:getCostItem(selfObj)
    local costHealth = spell:getCostHealth(selfObj)

    if costCharge and costCharge > 0 then
        if spell.item and costCharge <= spell:getItemCharge() then
            core.sendGlobalEvent('ModifyItemCharge', {amount = -costCharge, item = spell.item})
        else
            selfObj:sendEvent('SpellcastFailed', {message = '#{sMagicInsufficientCharge}', sound = spell:getFailureSound()})
            return false
        end
    end

    if costMagicka and costMagicka > 0 then
        local magicka = Actor.stats.dynamic.magicka(selfObj)
        if costMagicka <= magicka.current then
            selfObj:sendEvent('ModifyStat', {stat = 'magicka', amount = -costMagicka})
        else
            -- Note: This case does not play any sounds
            selfObj:sendEvent('SpellcastFailed', {message = '#{sMagicInsufficientSP}'})
            return false
        end
    end

    if costFatigue and costFatigue > 0 then
        selfObj:sendEvent('ModifyStat', {stat = 'fatigue', amount = -costFatigue})
    end

    if costHealth and costHealth > 0 then
        selfObj:sendEvent('ModifyStat', {stat = 'health', amount = costHealth})
    end

    if costItem and costItem > 0 then
        core.sendGlobalEvent('ConsumeItem', {amount = costItem, item = spell.item, actor = self.object})
    end

    return true
end

function Spellcast:cancel()
    if self.casting then
        if self.animation and self.animation:isPlaying() then
            self.animation:cancel()
        end
        self.casting = nil
        self.released = nil
        self.failed = nil
    end
end

function Spellcast:complete()
    if self.casting and not self.released then self:release() end
    self:cancel()
end

function Spellcast:start()
    if not I.ActorController.isReady() then
        return false
    end

    if not self:applyPower() then
        -- For some reason, a power already being used is the one condition where the rest is skipped entirely
        -- So we early out here
        return false
    end

    self.casting = true

    if self.breakInvisibility then
        selfObj:sendEvent('BreakInvisibility', {reason = 'spellcast', spell = self.spell:save()})
    end

    self.failed = not self:applyCosts()

    return true
end

function Spellcast:play()
    if self.casting or not self:start() then
        return false
    end

    -- Play the spellcast animation / release the spell
    if self.animation then
        self.spell:playCastingEffects(selfObj)
        I.SpellCasting.playMagicEffects('cast', self.spell:getEffects())
        local hasCallback = self.animation:setCallback(self.animation.params.releasekey, function()
            self:release()
        end)
        self.animation:play()
        if hasCallback then
            return true
        end
    end
    -- Not waiting for a release key, release spell immediately
    self:release()
    return true
end

function Spellcast:release()
    self.released = true
    if not self.failed and not self.godMode then
        if not self:rollChance() then
            self.failed = true
            selfObj:sendEvent('SpellcastFailed', {
                message = '#{sMagicSkillFail}',
                sound = self.spell:getFailureSound(),
                spell = self.spell:save(),
            })
        end
    end

    if not self.failed then
        local touchTarget = nil
        local touchHitPosition = nil
        touchTarget, touchHitPosition = I.ActorController.getTouchTarget()
        local eventParams = {
            spell = self.spell:save(),
            options = {
                caster = selfObj,
                ignoreResistances = self.godMode or self.ignoreResistances,
                ignoreSpellAbsorption = self.godMode or self.ignoreSpellAbsorption,
                ignoreReflect = self.godMode or self.ignoreReflect,
            },
        }

        if self.spell:hasEffectRange(core.magic.RANGE.Self) then
            eventParams.options.range = core.magic.RANGE.Self
            eventParams.target = selfObj
            core.sendGlobalEvent('Inflict', eventParams)
            if self.spell:hasAoe(core.magic.RANGE.Self) then
                eventParams.position = selfObj.position
                eventParams.options.ignore = {selfObj}
                core.sendGlobalEvent('ExplodeSpell', eventParams)
            end
        end

        if touchTarget and self.spell:hasEffectRange(core.magic.RANGE.Touch) then
            eventParams.options.range = core.magic.RANGE.Touch
            eventParams.target = touchTarget
            core.sendGlobalEvent('Inflict', eventParams)
            if self.spell:hasAoe(core.magic.RANGE.Touch) then
                eventParams.position = touchHitPosition
                eventParams.options.ignore = {touchTarget}
                core.sendGlobalEvent('ExplodeSpell', eventParams)
            end
        end

        -- Can't launch a magic projectile underwater
        if self.projectile and not Actor.isSwimming(selfObj) then
            core.sendGlobalEvent('LaunchProjectile', {
                actor = selfObj,
                spell = self.spell:save(),
                options = self.projectile,
                target = self.target,
            })
        end
        selfObj:sendEvent('SpellcastComplete', {spell = self.spell:save(), failed = self.failed})
    end
end

function Spellcast:update(dt)
    if self.casting then
        if not self.animation then
            self:complete()
            return true
        else
            self.animation:update(dt)
            if self.animation:isPlaying() then
                return false
            end
            self:complete()
            return true
        end
    end
    return true
end

function Spellcast:save()
    local saveData = {}
    for k,v in pairs(self) do
        if type(v) == 'table' and v.save ~= nil then
            saveData[k] = v:save()
        elseif type(v) ~= 'function' then
            saveData[k] = v
        end
    end
    return nil
end

function Spellcast:load(data)
    local cast = self:new()
    for k,v in pairs(data) do
        if type(v) == 'table' and v.classname ~= nil then
            cast[k] = I.Classes[v.classname]:load(v)
        else
            cast[k] = v
        end
    end

    if self.casting and self.animation then
        local hasCallback = self.animation:setCallback(self.animation.params.releasekey, function()
            self:release()
        end)
        anim:resume()
    end

    return cast
end

return Spellcast
