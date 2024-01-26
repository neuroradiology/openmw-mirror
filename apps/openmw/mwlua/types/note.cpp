#include "types.hpp"

#include <components/esm4/loadnote.hpp>
#include <components/lua/utilpackage.hpp>
#include <components/misc/convert.hpp>
#include <components/misc/resourcehelpers.hpp>
#include <components/resource/resourcesystem.hpp>

namespace sol
{
    template <>
    struct is_automagical<ESM4::Note> : std::false_type
    {
    };
}

namespace MWLua
{

    void addESM4NoteBindings(sol::table note, const Context& context)
    {
        addRecordFunctionBinding<ESM4::Note>(note, context, "ESM4Note");

        sol::usertype<ESM4::Note> record = context.mLua->sol().new_usertype<ESM4::Note>("ESM4_Terminal");
        record[sol::meta_function::to_string] = [](const ESM4::Note& rec) -> std::string {
            return "ESM4_Notel[" + ESM::RefId(rec.mId).toDebugString() + "]";
        };
        record["id"] = sol::readonly_property(
            [](const ESM4::Note& rec) -> std::string { return ESM::RefId(rec.mId).serializeText(); });
        record["soundId"] = sol::readonly_property(
            [](const ESM4::Note& rec) -> std::string { return ESM::RefId(rec.mSoundId).serializeText(); });
        record["topicId"] = sol::readonly_property(
            [](const ESM4::Note& rec) -> std::string { return ESM::RefId(rec.mTopicId).serializeText(); });
        record["noteType"] = sol::readonly_property([](const ESM4::Note& rec) -> std::string {
            switch (rec.mNoteType)
            {
                case 0:
                    return "Sound";
                case 1:
                    return "Text";
                case 2:
                    return "Image";
                case 3:
                    return "Voice";
                default:
                    return "Unknown"; // Handling unexpected values
            }
        });
        record["editorId"] = sol::readonly_property([](const ESM4::Note& rec) -> std::string { return rec.mEditorId; });
        record["text"] = sol::readonly_property([](const ESM4::Note& rec) -> std::string { return rec.mText; });
        record["name"] = sol::readonly_property([](const ESM4::Note& rec) -> std::string { return rec.mFullName; });
        record["model"] = sol::readonly_property(
            [](const ESM4::Note& rec) -> std::string { return Misc::ResourceHelpers::correctMeshPath(rec.mModel); });
    }
}
