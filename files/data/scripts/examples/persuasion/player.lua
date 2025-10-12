local ui = require("openmw.ui")
local aux_ui = require("openmw_aux.ui")
local I = require("openmw.interfaces")
local types = require("openmw.types")
local self = require("openmw.self")
local core = require("openmw.core")

local baseInterface = nil  -- will be assigned by `onInterfaceOverride`
local done = false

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

local npc = nil

local PT = I.DialogueController.PersuasionType

local function calculateProbabilities(npc)
    local currentDisposition = types.NPC.getDisposition(npc, self)

    local playerRating1, playerRating2, playerRating3 = getPersuasionRatings(self)
    local npcRating1, npcRating2, npcRating3 = getPersuasionRatings(npc)

    local d = 1 - 0.02 * math.abs(currentDisposition - 50); --wtf? makes no sense to take absolute value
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
    persuade = function(npc, type)
        ui.showMessage("You're trying to persuade " .. tostring(npc), {showInDialogue = false})
        baseInterface.persuade(npc, type)
        done = false
    end
}

setmetatable(interface, {
    __index = function(self, idx)
        return baseInterface[idx]
    end
})

return {
    interfaceName = "DialogueController",
    interface = interface,
    eventHandlers = {
        PersuasionStarted = function(data)
            npc = data.actor
            done = false

            --ui.showMessage("Your admire success chance is " .. admireChance .. "%", {showInDialogue = false})
            --ui.showMessage("You're trying to persuade " .. tostring(data.actor), {showInDialogue = false})
        end
    },
    engineHandlers = {
        onInterfaceOverride = function(base) baseInterface = base end,
        onUpdate = function(dt)
            if done then return end
            local e = I.UI.getLuaWindow("PersuasionDialog")
            if e and npc ~= nil then
                done = true
                local probs = calculateProbabilities(npc)

                local updateText = function(el, persuasionType)
                    if el and el.layout then
                        local suffix = "(" .. tostring(probs[persuasionType]) .. "%)"
                        local idx = string.find(el.layout.props.text, "(", 1, true)
                        if idx then
                            el.layout.props.text = string.sub(el.layout.props.text, 1, idx-1)
                        end
                        el.layout.props.text = el.layout.props.text .. suffix
                    end
                end

                local b = aux_ui.getNamedChild(e, "AdmireButton")
                updateText(b, PT.PT_Admire)
                b = aux_ui.getNamedChild(e, "TauntButton")
                updateText(b, PT.PT_Taunt)
                b = aux_ui.getNamedChild(e, "IntimidateButton")
                updateText(b, PT.PT_Intimidate)
                b = aux_ui.getNamedChild(e, "Bribe10Button")
                updateText(b, PT.PT_Bribe10)
                b = aux_ui.getNamedChild(e, "Bribe100Button")
                updateText(b, PT.PT_Bribe100)
                b = aux_ui.getNamedChild(e, "Bribe1000Button")
                updateText(b, PT.PT_Bribe1000)

                aux_ui.deepUpdate(e)
            end
        end
    },
}