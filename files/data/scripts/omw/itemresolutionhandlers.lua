local I = require('openmw.interfaces')
local auxUtil = require('openmw_aux.util')

local itemResolutionHandlers = {}

---
-- Loot table specifying how an item should be resolved.
-- @type LootInfo
-- @field [parent=#LootInfo] #GameObject container The container to place the resolved item into.
-- @field [parent=#LootInfo] #string id The record ID of the item or levelled list to resolve.
-- @field [parent=#LootInfo] #string owner The record ID of the owner of the item.
-- @field [parent=#LootInfo] #number count The amount of copies of the item to add.
-- @field [parent=#LootInfo] #boolean randomize If false and `id` refers to a `LevelledItemRecord`, skip the item.

return {
    interfaceName  = "ItemResolution",
    ---
    -- Allows to extend or override built-in item resolution mechanics.
    -- @module ItemResolution
    -- @context global
    -- @usage local I = require('openmw.interfaces')
    -- local types = require('openmw.types')
    -- local world = require('openmw.world')
    -- 
    -- -- Always select first item from levelled lists in containers.
    -- I.ItemResolution.addItemResolutionHandler(function(lootInfo)
    --     local list = types.LevelledItem.record(lootInfo.id)
    --     if (list and types.Container.objectIsInstance(lootInfo.container)) then
    --         local ref = world.createObject(list.items[1].id, lootInfo.count)
    --         ref:moveInto(types.Container.inventory(lootInfo.container))
    --         
    --         return false
    --     end
    -- end)
    interface = {
        --- Interface version
        -- @field [parent=#ItemResolution] #number version
        version = 1,

        --- Add a new OnResolveItem handler
        -- If `handler(lootInfo)` returns false, other handlers for
        -- the call will be skipped. 
        -- @function [parent=#ItemResolution] addOnResolveItemHandler
        -- @param #function handler A function with a single #LootInfo parameter.
        addItemResolutionHandler = function(handler)
            itemResolutionHandlers[#itemResolutionHandlers + 1] = handler
        end,

        --- Resolve an item according to the provided #LootInfo.
        -- @function [parent=#ItemResolution] onResolveItem
        -- @param #LootInfo lootInfo
        onResolveItem = function(lootInfo) auxUtil.callEventHandlers(itemResolutionHandlers, lootInfo) end,
    },

    engineHandlers = {
        _onResolveItem = function(container, id, owner, count, randomize)
            I.ItemResolution.onResolveItem({
                container = container,
                id = id,
                owner = owner,
                count = count,
                randomize = randomize,
            })
        end,
    },
}