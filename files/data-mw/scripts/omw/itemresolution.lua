local I = require('openmw.interfaces')
local world = require('openmw.world')
local types = require('openmw.types')

resolveItem = function(lootInfo)
	if (lootInfo.count < 1 or not lootInfo.id or lootInfo.id == "") then return end

    local list = types.LevelledItem.record(lootInfo.id)
    if (not list) then
        local ref = world.createObject(lootInfo.id, lootInfo.count)
        if (lootInfo.owner and lootInfo.owner ~= "") then ref.owner.recordId = lootInfo.owner end

        if (types.Actor.objectIsInstance(lootInfo.container)) then
            ref:moveInto(types.Actor.inventory(lootInfo.container))
            types.Actor.autoEquip(lootInfo.container)
        elseif (types.Container.objectIsInstance(lootInfo.container)) then
            ref:moveInto(types.Container.inventory(lootInfo.container))
        end
	elseif (lootInfo.randomize) then
		if (lootInfo.count > 1 and list.calculateForEach) then
			for i = 1, lootInfo.count do
				resolveItem({
					container = lootInfo.container, 
					id = lootInfo.id, 
					owner = lootInfo.owner, 
					count = 1, 
					randomize = lootInfo.randomize
				})
			end
		else
			local level = types.Actor.stats.level(world.players[1]).current
			local pick = list:getRandomId(level)

			resolveItem({
				container = lootInfo.container, 
				id = pick, 
				owner = lootInfo.owner, 
				count = lootInfo.count, 
				randomize = lootInfo.randomize
			})
		end
	end
end

I.ItemResolution.addItemResolutionHandler(resolveItem)