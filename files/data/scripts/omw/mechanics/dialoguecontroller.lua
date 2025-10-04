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
        persuade = function(actor, persuasionType)
            print("bar")
            types.NPC.persuade(persuasionType)
        end,
        PersuasionType = PersuasionType
    },
}