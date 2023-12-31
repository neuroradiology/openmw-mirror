local self = require('openmw.self')
local animation = require('openmw.animation')

local common = require('scripts.omw.mechanics.common')
local baseInterface = nil

function chooseAttackAnimation()
    local attackAnimation = baseInterface.chooseAttackAnimation()
    if not self.object.type.record(self).isBipedal and not animation.hasGroup(self, attackAnimation) then
        return common.chooseRandomAttackAnimation(self)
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
