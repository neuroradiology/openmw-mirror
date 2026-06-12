#ifndef OPENMW_ESSIMPORT_IMPORTINFO_H
#define OPENMW_ESSIMPORT_IMPORTINFO_H

#include <string>

#include <components/esm/refid.hpp>

namespace ESM
{
    class ESMReader;
}

namespace ESSImport
{

    struct INFO
    {
        ESM::RefId mTopic;
        ESM::RefId mInfo;

        // Treated as a string by ESM::JournalEntry
        std::string mActorRefId;

        void load(ESM::ESMReader& esm);
    };

}

#endif
