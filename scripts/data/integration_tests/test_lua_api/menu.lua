local testing = require('testing_util')
local matchers = require('matchers')
local menu = require('openmw.menu')

testing.registerMenuTest('save and load', function()
    menu.newGame()
    coroutine.yield()
    menu.saveGame('save and load')
    coroutine.yield()

    local directorySaves = {}
    directorySaves['save_and_load.omwsave'] = {
        playerName = '',
        playerLevel = 1,
        timePlayed = 0,
        description = 'save and load',
        contentFiles = {
            'builtin.omwscripts',
            'template.omwgame',
            'landracer.omwaddon',
            'the_hub.omwaddon',
            'mwscript.omwaddon',
            'test_lua_api.omwscripts',
        },
        creationTime = matchers.isAny(),
    }
    local expectedAllSaves = {}
    expectedAllSaves[' - 1'] = directorySaves

    testing.expectThat(menu.getAllSaves(), matchers.equalTo(expectedAllSaves))

    menu.loadGame(' - 1', 'save_and_load.omwsave')
    coroutine.yield()

    menu.deleteGame(' - 1', 'save_and_load.omwsave')
    testing.expectThat(menu.getAllSaves(), matchers.equalTo({}))
end)

testing.registerMenuTest('load while teleporting', function()
    menu.newGame()
    coroutine.yield()

    testing.runGlobalTest('load while teleporting - init player')

    menu.saveGame('load while teleporting')
    coroutine.yield()

    testing.runGlobalTest('load while teleporting - teleport')

    menu.loadGame(' - 1', 'load_while_teleporting.omwsave')
    coroutine.yield()

    menu.deleteGame(' - 1', 'load_while_teleporting.omwsave')
end)

testing.registerMenuTest('iterating nested layouts works', function()
    local aux_ui = require('openmw_aux.ui')
    local ui = require('openmw.ui')

    local element = ui.create({
        type = ui.TYPE.Container,
        name = "1",
        props = {},
        content = {
            {
                type = ui.TYPE.Container,
                name = "2",
                props = {
                    visible = true
                },
                content = {
                    {
                    type = ui.TYPE.Text,
                    name = "3",
                    props = {
                        text = "Hello there",
                        visible = true
                    },
                    }
                }
            }
        }
    })

    local results = {}
    for v in aux_ui.iterateNestedElements(element, function (e) return e.props and e.props.visible end) do
        table.insert(results, v)
    end

    if #results ~= 2 then
        error("iterateNestedElements returned unexpected number of results: " .. #results)
    end

    if results[1].name ~= "2" then
        error("first found element must have a name=2")
    end

    if results[2].name ~= "3" then
        error("second found element must have a name=3")
    end
end)

testing.registerMenuTest('searching layouts by name works', function()
    local aux_ui = require('openmw_aux.ui')
    local ui = require('openmw.ui')

    local element = ui.create({
        type = ui.TYPE.Container,
        name = "target1",
        props = {},
        content = {
            {
                type = ui.TYPE.Text,
                name = "target2",
                props = {
                    text = "This is target"
                }
            }
        }
    })

    local child = aux_ui.getNamedChild(element, "not-exist")
    if child then error("Element should not exist!") end

    child = aux_ui.getNamedChild(element, "target1")
    if not child then error("Element not found!") end

    child = aux_ui.getNamedChild(element, "target2")
    if not child then error("Element not found!") end
end)

local function registerGlobalTest(name, description)
   testing.registerMenuTest(description or name, function()
       menu.newGame()
       coroutine.yield()
       testing.runGlobalTest(name)
   end)
end

registerGlobalTest('crash in lua coroutine when accessing type (#8757)')
registerGlobalTest('timers')
registerGlobalTest('teleport')
registerGlobalTest('getGMST')
registerGlobalTest('MWScript')
registerGlobalTest('record stores')
registerGlobalTest('record creation')
registerGlobalTest('UTF-8 characters')
registerGlobalTest('UTF-8 strings')
registerGlobalTest('memory limit')
registerGlobalTest('vfs')
registerGlobalTest('commit crime')
registerGlobalTest('record model property')
registerGlobalTest('nan float', 'world.setGameTimeScale should not accept nan')
registerGlobalTest('nan vector', 'weather.stormDirection should not accept a vector with a nan component')

registerGlobalTest('player yaw rotation', 'rotating player with controls.yawChange should change rotation')
registerGlobalTest('player pitch rotation', 'rotating player with controls.pitchChange should change rotation')
registerGlobalTest('player pitch and yaw rotation', 'rotating player with controls.pitchChange and controls.yawChange should change rotation')
registerGlobalTest('player rotation', 'rotating player should not lead to nan rotation')
registerGlobalTest('player forward running')
registerGlobalTest('player diagonal walking')
registerGlobalTest('findPath')
registerGlobalTest('findPath with checkpoints')
registerGlobalTest('findRandomPointAroundCircle')
registerGlobalTest('castNavigationRay')
registerGlobalTest('findNearestNavMeshPosition')
registerGlobalTest('player memory limit')
registerGlobalTest('player weapon attack', 'player with equipped weapon on attack should damage health of other actors')
registerGlobalTest('mwscript magic interactions')

return {
    engineHandlers = {
        onFrame = testing.makeUpdateMenu(),
    },
    eventHandlers = testing.menuEventHandlers,
}
