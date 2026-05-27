-- TODO: Turn into settings
local debugMode = true
local warningIsError = true

local function mergeArrays(t1, t2)
    local t3 = {}
    for _, v in ipairs(t1) do
        t3[#t3+1] = v
    end
    for _, v in ipairs(t2) do
        t3[#t3+1] = v
    end
    return t3
end

local function keyInArray(k1, array)
    for _, k2 in ipairs(array) do
        if k1 == k2 then
            return true
        end
    end
    return false
end

local validLayoutFields = {
    "type",
    "name",
    "layer",
    "template",
    "props",
    "events",
    "content",
    "external",
    "userData"
}

local function validateLayout(baseProps, widgetProps, options)
    if not debugMode then
        -- If debug mode is not enable, all validation calls should be no-ops
        return
    end

    local p = warningIsError and error or print

    for key,_ in pairs(options) do
        if not keyInArray(key, validLayoutFields) then
            p('Unused key '..tostring(key)..' in layout')
        end
    end

    local allProps = mergeArrays(baseProps or {}, widgetProps or {})

    for key,_ in pairs(options.props or {}) do
        if not keyInArray(key, allProps) then
            p('Unused key '..tostring(key)..' in props')
        end
    end
end

return {
    interfaceName = 'Debug',
    interface = {
        version = 1,
        validateLayout = validateLayout,
    }
}
