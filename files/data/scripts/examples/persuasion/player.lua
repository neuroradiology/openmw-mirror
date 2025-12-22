local I = require("openmw.interfaces")
local types = require("openmw.types")
local self = require("openmw.self")
local core = require("openmw.core")

local baseInterface = nil  -- will be assigned by `onInterfaceOverride`

local getFatigueTerm = function(actor)
    local stat = types.Actor.stats
    local max = stat.dynamic.fatigue(actor).base + stat.dynamic.fatigue(actor).modifier;
    local current = stat.dynamic.fatigue(actor).current;

    local normalised;
    if math.floor(max) == 0 then
        normalised = 1
    else
        normalised = math.max(0, current / max)
    end

    local fFatigueBase = core.getGMST("fFatigueBase")
    local fFatigueMult = core.getGMST("fFatigueMult")

    return fFatigueBase - fFatigueMult * (1 - normalised);
end

local getPersuasionRatings = function(actor)
    local stat = types.Actor.stats
    local npcStat = types.NPC.stats
    local persTerm = stat.attributes.personality(actor).modified / core.getGMST("fPersonalityMod")
    local luckTerm = stat.attributes.luck(actor).modified / core.getGMST("fLuckMod")
    local repTerm = types.NPC.getReputation(actor) * core.getGMST("fReputationMod")
    local fatigueTerm = getFatigueTerm(actor)
    local levelTerm = stat.level(actor).current * core.getGMST("fLevelMod")

    local rating1 = (repTerm + luckTerm + persTerm + npcStat.skills.speechcraft(actor).modified) * fatigueTerm;
    if (types.Player.objectIsInstance(actor)) then
        local rating2 = rating1 + levelTerm -- why fatigue is not counted here?
        local rating3 = (npcStat.skills.mercantile(actor).modified + luckTerm + persTerm) * fatigueTerm
        return rating1, rating2, rating3
    else
        local rating2 = rating1 + levelTerm * fatigueTerm
        local rating3 = (npcStat.skills.mercantile(actor).modified + repTerm + luckTerm + persTerm) * fatigueTerm
        return rating1, rating2, rating3
    end
end

local PT = I.DialogueController.PersuasionType

local function calculateProbabilities(npc)
    local currentDisposition = types.NPC.getDisposition(npc, self)

    local playerRating1, playerRating2, playerRating3 = getPersuasionRatings(self)
    local npcRating1, npcRating2, npcRating3 = getPersuasionRatings(npc)

    local d = 1 - 0.02 * math.abs(currentDisposition - 50);
    local target1 = d * (playerRating1 - npcRating1 + 50);
    local target2 = d * (playerRating2 - npcRating2 + 50);
    local target3_ = d * (playerRating3 - npcRating3 + 50)

    local iPerMinChance = core.getGMST("iPerMinChance");

    local res = {}
    res[PT.PT_Admire] = math.max(target1, iPerMinChance)
    res[PT.PT_Taunt] = math.max(target1, iPerMinChance)
    res[PT.PT_Intimidate] = math.max(target2, iPerMinChance)
    res[PT.PT_Bribe10] = target3_ + core.getGMST("fBribe10Mod")
    res[PT.PT_Bribe100] = target3_ + core.getGMST("fBribe100Mod")
    res[PT.PT_Bribe1000] = target3_ + core.getGMST("fBribe1000Mod")

    for k,v in pairs(res) do
        res[k] = math.floor(v)
    end

    return res
end

local interface = {
    version = 1,
}
function interface:action(npc, persuasionType, args)
    print("action")
    if not self.probs then
        self.probs = calculateProbabilities(npc)
    end

    local suffix = "(" .. tostring(self.probs[persuasionType]) .. "%)"
    args.text = args.text .. suffix
    return baseInterface.action(self, npc, persuasionType, args)
end


setmetatable(interface, {
    __index = function(self, idx)
        local v = baseInterface[idx]
        if type(v) == "function" then
            local wrapper = {}
            setmetatable(wrapper, {
                __call = function(selfSelf, argSelf, ...)
                    return v(interface, ...)
                end
            })
            return wrapper
        else
            return v
        end
    end
})

return {
    interfaceName = "PersuasionDialog",
    interface = interface,
    eventHandlers = {
        PersuasionStarted = function(data)
            print("Persuasion started")
        end,
        PersuasionFinished = function()
            interface.probs = nil
        end
    },
    engineHandlers = {
        onInterfaceOverride = function(base)
            print("overriden")
            baseInterface = base
        end
    },
}