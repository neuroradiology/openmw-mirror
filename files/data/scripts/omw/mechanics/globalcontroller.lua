local async = require('openmw.async')
local types = require('openmw.types')
local Actor = types.Actor
local Player = types.Player
local Lockable = types.Lockable
local Item = require('openmw.types').Item
local I = require('openmw.interfaces')
local util = require('openmw.util')
local world = require('openmw.world')
local core = require('openmw.core')
local common = require('scripts.omw.mechanics.common')

local function onModifyItemCharge(data)
    local amount = data.amount
    local item = data.item
    if item and amount and amount ~= 0 then
        local itemData = Item.itemData(item)
        local charge = itemData.enchantmentCharge
        if amount < 0 and charge + amount < 0 then
            amount = -charge
            print('Warning: Tried to consume more charge than available to the item')
        end
        itemData.enchantmentCharge = charge + amount
    end
end

local function onConsumeItem(data)
    local item = data.item
    local amount = data.amount
    if amount > item.count then
        print('Warning: tried to consume '..tostring(amount)..' '..tostring(item)..'s, but there were only '..tostring(item.count))
        amount = item.count
    end
    item:remove(amount)
end

local function onPlaySound3d(data)
    if data.sound then
        core.sound.playSound3d(data.sound, data.position, data.options)
    elseif data.file then
        core.sound.playSoundFile3d(data.file, data.position, data.options)
    end
end

local function onModifyItemCondition(data)
    local itemData = Item.itemData(data.item)
    itemData.condition = math.min(data.item.type.record(data.item).health, math.max(0, itemData.condition + data.amount))

    -- Force unequip broken items
    if data.actor and itemData.condition <= 0 then
        data.actor:sendEvent('Unequip', {item = data.item})
    end
end

local function trapHandler(obj, actor)
    local locked = Lockable.isLocked(obj)
    local trapSpell = Lockable.getTrapSpell(obj)
    if trapSpell and not locked then
        I.SpellCasting.castSpell{
            id = trapSpell.id,
            caster = obj,
            target = actor
        }
        -- calling Lockable.setTrapSpell directly here causes a problem with order of operations.
        -- Opening trapped containers/doors should trigger the trap and not open the door/container.
        -- But if we set the trap spell to nil here, the engine won't see it as trapped, and will
        -- open the door/container right away.
        -- Using an event delays nulling the trap spell one frame, and allows for event handlers.
        core.sendGlobalEvent('SetTrapSpell', {target = obj})
        core.sendGlobalEvent('PlaySound3d', {sound = 'Disarm Trap Fail', position = obj.position})
    end
end

I.Activation.addHandlerForType(types.Door, trapHandler)
I.Activation.addHandlerForType(types.Container, trapHandler)

return {
    eventHandlers = {
        ModifyItemCharge = onModifyItemCharge,
        SpawnVfx = function(data)
            world.vfx.spawn(data.model, data.position, data.options)
        end,
        PlaySound3d = onPlaySound3d,
        ConsumeItem = onConsumeItem,
        Lock = function(data)
            Lockable.lock(data.target, data.magnitude)
        end,
        Unlock = function(data)
            Lockable.unlock(data.target)
        end,
        ModifyItemCondition = onModifyItemCondition,
        SetTrapSpell = function(data) Lockable.setTrapSpell(data.target, data.spellId) end,
    },
}
