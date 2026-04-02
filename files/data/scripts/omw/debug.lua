-- TODO: Turn into settings
local debugMode = true
local warningIsError = true

-- Flattens an input table by concatenating input keys with a . separator
-- recursively applied to table values
-- For example, a table like
-- {
--     events = {
--         selected = function() blah blah blah end,
--         canceled = function() blah blah blah end,
--     },
-- },
-- Gets flattened to
-- {
--     'events.selected',
--     'events.canceled',
-- }
local function flattenInput(prefix, out, table)
    for k, v in pairs(table) do
        if type(v) == 'table' then
            flattenInput(prefix..k..'.', out, v)
        elseif type(k) == 'string' then
            out[prefix..k] = true
        end
    end
end

-- Similar to flattenInput, but works on signature tables which uses
-- arrays of member variable names instead of k/v pairs
-- For example, a table like
-- required = {
--     events = {
--         'selected',
--         'canceled',
--     },
-- },
-- Gets flattened to
-- {
--     'events.selected',
--     'events.canceled',
-- }
local function flattenSignature(prefix, out, table)
    for k, v in pairs(table) do
        if type(v) == 'table' then
            flattenSignature(prefix..k..'.', out, v)
        elseif type(v) == 'string' then
            out[prefix..v] = true
        end
    end
end

local function validate(input, options)
    if not debugMode then
        -- If debug mode is not enable, all validation calls should be no-ops
        return
    end

    local required = {}
    flattenSignature('', required, options.required or {})
    local flattenedInput = {}
    flattenInput('', flattenedInput, input or {})
    for k, _ in pairs(required) do
        if not flattenedInput[k] then
        --    error('Missing input '..k)
        end
    end

    if options.noWarnUnused or input.noWarnUnused then
        return
    end

    local optional = {}
    flattenSignature('', optional, options.optional or {})

    local p = warningIsError and error or print

    for k, v in pairs(flattenedInput) do
        if not (required[k] or optional[k]) then
            p('Warning: Unused argument "'..k..'" in call')
        end
    end
end

return {
    interfaceName = 'Debug',
    interface = {
        version = 1,
        validate = validate,
    }
}
