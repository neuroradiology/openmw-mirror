local types = require("openmw.types")

local PersuasionType =
{
    PT_Admire = 0,
    PT_Intimidate = 1,
    PT_Taunt = 2,
    PT_Bribe10 = 3,
    PT_Bribe100 = 4,
    PT_Bribe1000 = 5
};

return {
    interfaceName = "DialogueController",
    interface = {
        version = 1,
        persuade = function(npc, persuasionType)
            --native implementation of persuade stores current dialogue npc inside
            --but overrides in lua mods may access this npc from the argument
            types.NPC.persuade(persuasionType)
        end,
        PersuasionType = PersuasionType
    },
}