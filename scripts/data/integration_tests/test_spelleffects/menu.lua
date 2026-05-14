local testing = require('testing_util')
local menu = require('openmw.menu')

local TEST_NAMES = {
    'reflect bounces harmful spell back to caster',
    'reflect skipped when ignoreReflect set',
    'absorb removes spell and refunds target magicka',
    'partial resist halves applied magnitude',
    'fully resisted spell is removed',
    'god mode bypasses harmful effect on player',

    'damage health',
    'drain health',
    'restore health',
    'fortify health',

    'custom spell effect',

    'mod handler runs LIFO and can short-circuit chain',
    'effect.applied transitions to true after first dispatch',
}

for _, name in ipairs(TEST_NAMES) do
    testing.registerMenuTest(name, function()
        menu.newGame()
        coroutine.yield()
        testing.runGlobalTest(name)
    end)
end

return {
    engineHandlers = {
        onFrame = testing.makeUpdateMenu(),
    },
    eventHandlers = testing.menuEventHandlers,
}
