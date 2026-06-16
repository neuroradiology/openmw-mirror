local self = require('openmw.self')
local animation = require('openmw.animation')
local types = require('openmw.types')
local Actor = types.Actor
local common = require('scripts.omw.mechanics.common')
local baseInterface = nil


local function chooseRandomGroup(obj, group)
    local numGroups = 0
    while animation.hasGroup(obj, group..tostring(numGroups + 1)) do
        numGroups = numGroups + 1
    end

    local min = 1
    if animation.hasGroup(obj, group) then
        min = 0
    end

    local selected = math.random(min, numGroups - 1)

    if selected == 0 then
        return group
    else
        return group..tostring(selected)
    end
end

local function chooseRandomAttackAnimation(obj)
    local group = "attack"
    if(Actor.isSwimming(obj)) then
        group = "swimattack"
    end
    return chooseRandomGroup(obj, group)
end

local function chooseAttackAnimation()
    local attackAnimation = baseInterface.chooseAttackAnimation()
    if not self.object.type.record(self).isBiped and not animation.hasGroup(self, attackAnimation) then
        return chooseRandomAttackAnimation(self)
    end
    return attackAnimation
end

local interface = {
    chooseAttackAnimation = chooseAttackAnimation,
}

return {
    interfaceName = 'ActorController',
    interface = interface,

    engineHandlers = {
        onInterfaceOverride = function(base)
            baseInterface = base
            common.overrideInterface(interface, base)
        end,
    }
}
