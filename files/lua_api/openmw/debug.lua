---
-- Provides an interface to the engine debug utils.
-- @context player
-- @module Debug
-- @usage local debug = require('openmw.debug')


---
-- Rendering modes
-- @type RENDER_MODE
-- @field [parent=#RENDER_MODE] #number CollisionDebug
-- @field [parent=#RENDER_MODE] #number Wireframe
-- @field [parent=#RENDER_MODE] #number Pathgrid
-- @field [parent=#RENDER_MODE] #number Water
-- @field [parent=#RENDER_MODE] #number Scene
-- @field [parent=#RENDER_MODE] #number NavMesh
-- @field [parent=#RENDER_MODE] #number ActorsPaths
-- @field [parent=#RENDER_MODE] #number RecastMesh

---
-- Rendering mode values
-- @field [parent=#Debug] #RENDER_MODE RENDER_MODE

---
-- Toggles rendering mode
-- @function [parent=#Debug] toggleRenderMode
-- @param #RENDER_MODE value

---
-- Toggles god mode
-- @function [parent=#Debug] toggleGodMode

---
-- Is god mode enabled
-- @function [parent=#Debug] isGodMode
-- @return #boolean

---
-- Toggles AI
-- @function [parent=#Debug] toggleAI

---
-- Is AI enabled
-- @function [parent=#Debug] isAIEnabled
-- @return #boolean

---
-- Toggles collisions
-- @function [parent=#Debug] toggleCollision

---
-- Is player collision enabled
-- @function [parent=#Debug] isCollisionEnabled
-- @return #boolean

---
-- Toggles MWScripts
-- @function [parent=#Debug] toggleMWScript

---
-- Is MWScripts enabled
-- @function [parent=#Debug] isMWScriptEnabled
-- @return #boolean

---
-- Reloads all Lua scripts
-- @function [parent=#Debug] reloadLua

---
-- Navigation mesh rendering modes
-- @type NAV_MESH_RENDER_MODE
-- @field [parent=#NAV_MESH_RENDER_MODE] #number AreaType
-- @field [parent=#NAV_MESH_RENDER_MODE] #number UpdateFrequency

---
-- Navigation mesh rendering mode values
-- @field [parent=#Debug] #NAV_MESH_RENDER_MODE NAV_MESH_RENDER_MODE

---
-- Sets navigation mesh rendering mode
-- @function [parent=#Debug] setNavMeshRenderMode
-- @param #NAV_MESH_RENDER_MODE value

---
-- Enable/disable automatic reload of modified shaders
-- @function [parent=#Debug] setShaderHotReloadEnabled
-- @param #boolean value

---
-- To reload modified shaders
-- @function [parent=#Debug] triggerShaderReload

--
-- For stable multi-shape rendering, wrap your draw calls between `debug.beginFrame()` and
-- `debug.endFrame()`. This batches all submitted shapes into the same frame. Without the
-- bracket calls the engine auto-commits after each draw, which is fine for single calls but
-- may cause visible flashing if Lua draws multiple shapes per frame.

---
-- Begins a manual debug submission batch. Call this before issuing multiple draw calls in the same frame.
-- Shapes are accumulated until `debug.endFrame()` is called.
-- @function [parent=#Debug] beginFrame

---
-- Finalizes the current debug submission batch started by `debug.beginFrame()` and commits it to the renderer.
-- Safe to call even if `debug.beginFrame()` was not invoked (it will simply do nothing).
-- @function [parent=#Debug] endFrame

--
--- Draws a cube in the world for one frame.
-- @function [parent=#Debug] drawCube
-- @param openmw.util#Vector3 position Center position of the cube
-- @param openmw.util#Transform rotation (optional) Rotation as quaternion (default: no rotation)
-- @param openmw.util#Vector3 size (optional) Size as (width, length, height) (default: 50, 50, 50)
-- @param openmw.util#Vector3 color (optional) RGB color values 0-1, can use debug.COLOR constants or custom util.vector3(r, g, b) (default: white)
-- @param #boolean wireframe (optional) Draw as wireframe (default: false)
-- @param #number lineThickness (optional) Line thickness in pixels for wireframes (default: 2.0)
-- @usage debug.drawCube(position, nil, util.vector3(100, 50, 75), debug.COLOR.red) -- red cube
-- @usage debug.drawCube(position, util.transform.rotateZ(math.rad(45)), util.vector3(60, 60, 60), util.vector3(0, 1, 0), true, 4.0) -- green wireframe cube, 4px lines

---
-- Draws a sphere in the world for one frame
-- @function [parent=#Debug] drawSphere
-- @param openmw.util#Vector3 position Center position of the sphere
-- @param openmw.util#Transform rotation (optional) Rotation as quaternion - only affects ellipsoids (default: no rotation)
-- @param openmw.util#Vector3 size (optional) Radius as (radiusX, radiusY, radiusZ) - use equal values for perfect sphere (default: 50, 50, 50)
-- @param openmw.util#Vector3 color (optional) RGB color values 0-1, can use debug.COLOR constants or custom util.vector3(r, g, b) (default: white)
-- @param #boolean wireframe (optional) Draw as wireframe (default: false)
-- @param #number lineThickness (optional) Line thickness in pixels for wireframes (default: 2.0)
-- @usage debug.drawSphere(position, nil, util.vector3(60, 60, 60), debug.COLOR.blue) -- sphere with radius 60
-- @usage debug.drawSphere(position, util.transform.rotateX(math.rad(45)), util.vector3(40, 40, 80), util.vector3(0.5, 0, 0.5), true, 3.0) -- wireframe ellipsoid, 3px lines
-- @usage debug.drawSphere(position, rotation, util.vector3(100, 100, 1), debug.COLOR.green) -- 2D circle (flat sphere with Z=1)

---
-- Draws a cylinder in the world for one frame.
-- @function [parent=#Debug] drawCylinder
-- @param openmw.util#Vector3 position Center position of the cylinder
-- @param openmw.util#Transform rotation (optional) Rotation as quaternion to orient the cylinder (default: points up along Z axis)
-- @param openmw.util#Vector3 size (optional) Size as (radiusTop, radiusBottom, height). For cone: use (0, radiusBottom, height) (default: 50, 50, 50)
-- @param openmw.util#Vector3 color (optional) RGB color values 0-1, can use debug.COLOR constants or custom util.vector3(r, g, b) (default: white)
-- @param #boolean wireframe (optional) Draw as wireframe (default: false)
-- @param #number lineThickness (optional) Line thickness in pixels for wireframes (default: 2.0)
-- @usage debug.drawCylinder(position, nil, util.vector3(40, 40, 120), debug.COLOR.yellow) -- cylinder radius 40, height 120
-- @usage debug.drawCylinder(position, nil, util.vector3(0, 50, 100), debug.COLOR.cyan, true, 5.0) -- wireframe cone, 5px lines
-- @usage debug.drawCylinder(position, nil, util.vector3(30, 60, 100), debug.COLOR.green) -- truncated cone/tapered cylinder

---
-- Draws a line in the world for one frame
-- @function [parent=#Debug] drawLine
-- @param openmw.util#Vector3 start Start position of the line
-- @param openmw.util#Vector3 end End position of the line
-- @param openmw.util#Vector3 color (optional) RGB color values 0-1, can use debug.COLOR constants or custom util.vector3(r, g, b) (default: white)
-- @param #number lineThickness (optional) Line thickness in pixels (default: 2.0)
-- @usage debug.drawLine(player.position, target.position, debug.COLOR.cyan, 4.0)
-- @usage debug.drawLine(startPos, endPos, util.vector3(1, 0.5, 0)) -- orange line, default thickness

---
-- Predefined color constants for debug visualization.
-- You can also create custom colors using util.vector3(r, g, b) where r, g, b are values from 0.0 to 1.0.
-- Example: util.vector3(1, 0.5, 0) creates orange, util.vector3(0.5, 0, 0.5) creates purple.
-- @type COLOR
-- @field [parent=#COLOR] openmw.util#Vector3 white
-- @field [parent=#COLOR] openmw.util#Vector3 red
-- @field [parent=#COLOR] openmw.util#Vector3 green
-- @field [parent=#COLOR] openmw.util#Vector3 blue
-- @field [parent=#COLOR] openmw.util#Vector3 yellow
-- @field [parent=#COLOR] openmw.util#Vector3 cyan
-- @field [parent=#COLOR] openmw.util#Vector3 magenta
-- @field [parent=#COLOR] openmw.util#Vector3 black
-- @field [parent=#COLOR] openmw.util#Vector3 darkGrey

---
-- Color constants
-- @field [parent=#Debug] #COLOR COLOR

return nil
