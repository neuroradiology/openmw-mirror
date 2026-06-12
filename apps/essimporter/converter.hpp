#ifndef OPENMW_ESSIMPORT_CONVERTER_H
#define OPENMW_ESSIMPORT_CONVERTER_H

#include <algorithm>
#include <limits>
#include <regex>

#include <osg/Image>
#include <osg/ref_ptr>

#include <components/esm/refid.hpp>
#include <components/esm3/cellstate.hpp>
#include <components/esm3/custommarkerstate.hpp>
#include <components/esm3/dialoguestate.hpp>
#include <components/esm3/esmreader.hpp>
#include <components/esm3/esmwriter.hpp>
#include <components/esm3/globalscript.hpp>
#include <components/esm3/journalentry.hpp>
#include <components/esm3/loadbook.hpp>
#include <components/esm3/loadcell.hpp>
#include <components/esm3/loadclas.hpp>
#include <components/esm3/loadcrea.hpp>
#include <components/esm3/loadfact.hpp>
#include <components/esm3/loadglob.hpp>
#include <components/esm3/projectilestate.hpp>
#include <components/esm3/queststate.hpp>
#include <components/esm3/stolenitems.hpp>
#include <components/esm3/weatherstate.hpp>
#include <components/misc/strings/algorithm.hpp>

#include "importcntc.hpp"
#include "importcrec.hpp"

#include "importcellref.hpp"
#include "importdial.hpp"
#include "importercontext.hpp"
#include "importgame.hpp"
#include "importinfo.hpp"
#include "importjour.hpp"
#include "importklst.hpp"
#include "importproj.h"
#include "importques.hpp"
#include "importscpt.hpp"
#include "importsplm.h"

#include "convertacdt.hpp"
#include "convertnpcc.hpp"
#include "convertplayer.hpp"
#include "convertscpt.hpp"

#include "apps/openmw/mwworld/esmstore.hpp"

namespace ESSImport
{
    class Converter
    {
    public:
        /// @return the order for writing this converter's records to the output file, in relation to other converters
        virtual int getStage() const { return 1; }

        virtual ~Converter() = default;

        void setContext(Context& context) { mContext = &context; }
        void setDataStore(MWWorld::ESMStore& dataStore) { mDataStore = &dataStore; }

        /// @note The load method of ESM records accept the deleted flag as a parameter.
        /// I don't know can the DELE sub-record appear in saved games, so the deleted flag will be ignored.
        virtual void read(ESM::ESMReader& esm) {}

        /// Called after the input file has been read in completely, which may be necessary
        /// if the conversion process relies on information in other records
        virtual void write(ESM::ESMWriter& esm) const {}

    protected:
        Context* mContext;
        MWWorld::ESMStore* mDataStore;

        std::string getGMST(std::string_view id) const
        {
            return mDataStore->get<ESM::GameSetting>().find(id)->mValue.getString();
        }
    };

    /// Default converter: simply reads the record and writes it unmodified to the output
    template <typename T>
    class DefaultConverter : public Converter
    {
    public:
        int getStage() const override { return 0; }

        void read(ESM::ESMReader& esm) override
        {
            T record;
            bool isDeleted = false;

            record.load(esm, isDeleted);
            mRecords[record.mId] = record;
        }

        void write(ESM::ESMWriter& esm) const override
        {
            for (auto it = mRecords.begin(); it != mRecords.end(); ++it)
            {
                esm.startRecord(T::sRecordId);
                it->second.save(esm);
                esm.endRecord(T::sRecordId);
            }
        }

    protected:
        std::map<ESM::RefId, T> mRecords;
    };

    class ConvertNPC : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::NPC npc;
            bool isDeleted = false;

            npc.load(esm, isDeleted);
            if (npc.mId != "player")
            {
                // Handles changes to the NPC struct, but since there is no index here
                // it will apply to ALL instances of the class. seems to be the reason for the
                // "feature" in MW where changing AI settings of one guard will change it for all guards of that refID.
                mContext->mNpcs[npc.mId] = npc;
            }
            else
            {
                mContext->mPlayer.mObject.mCreatureStats.mLevel = npc.mNpdt.mLevel;
                mContext->mPlayerBase = npc;
                // FIXME: player start spells and birthsign spells aren't listed here,
                // need to fix openmw to account for this
                mContext->mPlayer.mObject.mCreatureStats.mSpells.mSpells = npc.mSpells.mList;

                // Clear the list now that we've written it, this prevents issues cropping up with
                // ensureCustomData() in OpenMW tripping over no longer existing spells, where an error would be fatal.
                mContext->mPlayerBase.mSpells.mList.clear();

                // Same with inventory. Actually it's strange this would contain something, since there's already an
                // inventory list in NPCC. There seems to be a fair amount of redundancy in this format.
                mContext->mPlayerBase.mInventory.mList.clear();
            }
        }
    };

    class ConvertCREA : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            // See comment in ConvertNPC
            ESM::Creature creature;
            bool isDeleted = false;

            creature.load(esm, isDeleted);
            mContext->mCreatures[creature.mId] = creature;
        }
    };

    // Do we need ConvertCONT?
    // I've seen a CONT record in a certain save file, but the container contents in it
    // were identical to a corresponding CNTC record. See previous comment about redundancy...

    class ConvertGlobal : public DefaultConverter<ESM::Global>
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::Global global;
            bool isDeleted = false;

            global.load(esm, isDeleted);
            if (global.mId == "gamehour")
                mContext->mHour = global.mValue.getFloat();
            if (global.mId == "day")
                mContext->mDay = global.mValue.getInteger();
            if (global.mId == "month")
                mContext->mMonth = global.mValue.getInteger();
            if (global.mId == "year")
                mContext->mYear = global.mValue.getInteger();
            mRecords[global.mId] = global;
        }
    };

    class ConvertClass : public DefaultConverter<ESM::Class>
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::Class classRecord;
            bool isDeleted = false;

            classRecord.load(esm, isDeleted);
            if (classRecord.mId == "NEWCLASSID_CHARGEN")
                mContext->mCustomPlayerClassName = classRecord.mName;

            mRecords[classRecord.mId] = classRecord;
        }
    };

    class ConvertBook : public DefaultConverter<ESM::Book>
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::Book book;
            bool isDeleted = false;

            book.load(esm, isDeleted);
            if (book.mData.mSkillId == -1)
                mContext->mPlayer.mObject.mNpcStats.mUsedIds.push_back(book.mId);

            mRecords[book.mId] = book;
        }
    };

    class ConvertNPCC : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            auto id = esm.getHNRefId("NAME");
            NPCC npcc;
            npcc.load(esm);
            if (id == "PlayerSaveGame")
            {
                convertNPCC(npcc, mContext->mPlayer.mObject);
            }
            else
            {
                int index = npcc.mNPDT.mIndex;
                mContext->mNpcChanges.insert(std::make_pair(std::make_pair(index, id), npcc));
            }
        }
    };

    class ConvertREFR : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            CellRef refr;
            refr.load(esm);
            assert(refr.mIndexedRefId == "PlayerSaveGame");
            mContext->mPlayer.mObject.mPosition = refr.mPos;

            ESM::CreatureStats& cStats = mContext->mPlayer.mObject.mCreatureStats;
            convertACDT(refr.mActorData.mACDT, cStats);

            ESM::NpcStats& npcStats = mContext->mPlayer.mObject.mNpcStats;
            convertNpcData(refr.mActorData, npcStats);

            mSelectedSpell = refr.mActorData.mSelectedSpell;
            if (!refr.mActorData.mSelectedEnchantItem.empty())
            {
                ESM::InventoryState& invState = mContext->mPlayer.mObject.mInventory;

                for (uint32_t i = 0; i < static_cast<uint32_t>(invState.mItems.size()); ++i)
                {
                    // FIXME: in case of conflict (multiple items with this refID) use the already equipped one?
                    if (invState.mItems[i].mRef.mRefID == refr.mActorData.mSelectedEnchantItem)
                        invState.mSelectedEnchantItem = i;
                }
            }
        }
        void write(ESM::ESMWriter& esm) const override
        {
            esm.startRecord(ESM::REC_ASPL);
            esm.writeHNRefId("ID__", mSelectedSpell);
            esm.endRecord(ESM::REC_ASPL);
        }

    private:
        ESM::RefId mSelectedSpell;
    };

    class ConvertPCDT : public Converter
    {
    public:
        ConvertPCDT()
            : mFirstPersonCam(true)
            , mTeleportingEnabled(true)
            , mLevitationEnabled(true)
        {
        }

        void read(ESM::ESMReader& esm) override
        {
            PCDT pcdt;
            pcdt.load(esm);

            convertPCDT(pcdt, mContext->mPlayer, mContext->mDialogueState.mKnownTopics, mFirstPersonCam,
                mTeleportingEnabled, mLevitationEnabled, mContext->mControlsState);
        }
        void write(ESM::ESMWriter& esm) const override
        {
            esm.startRecord(ESM::REC_ENAB);
            esm.writeHNT("TELE", mTeleportingEnabled);
            esm.writeHNT("LEVT", mLevitationEnabled);
            esm.endRecord(ESM::REC_ENAB);

            esm.startRecord(ESM::REC_CAM_);
            esm.writeHNT("FIRS", mFirstPersonCam);
            esm.endRecord(ESM::REC_CAM_);
        }

    private:
        bool mFirstPersonCam;
        bool mTeleportingEnabled;
        bool mLevitationEnabled;
    };

    class ConvertCNTC : public Converter
    {
        void read(ESM::ESMReader& esm) override
        {
            auto id = esm.getHNRefId("NAME");
            CNTC cntc;
            cntc.load(esm);
            mContext->mContainerChanges.insert(std::make_pair(std::make_pair(cntc.mIndex, id), cntc));
        }
    };

    class ConvertCREC : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            auto id = esm.getHNRefId("NAME");
            CREC crec;
            crec.load(esm);
            mContext->mCreatureChanges.insert(std::make_pair(std::make_pair(crec.mIndex, id), crec));
        }
    };

    class ConvertFMAP : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override;
        void write(ESM::ESMWriter& esm) const override;

    private:
        osg::ref_ptr<osg::Image> mGlobalMapImage;
    };

    class ConvertCell : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override;
        void write(ESM::ESMWriter& esm) const override;

    private:
        struct Cell
        {
            ESM::Cell mCell;
            std::vector<CellRef> mRefs;
            std::vector<unsigned int> mFogOfWar;
        };

        std::map<std::string, Cell, Misc::StringUtils::CiComp> mIntCells;
        std::map<std::pair<int, int>, Cell> mExtCells;

        std::vector<ESM::CustomMarker> mMarkers;

        void writeCell(const Cell& cell, ESM::ESMWriter& esm) const;
    };

    class ConvertKLST : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            KLST klst;
            klst.load(esm);
            mKillCounter = klst.mKillCounter;

            mContext->mPlayer.mObject.mNpcStats.mWerewolfKills = klst.mWerewolfKills;
        }

        void write(ESM::ESMWriter& esm) const override
        {
            esm.startRecord(ESM::REC_DCOU);
            for (const auto& [id, count] : mKillCounter)
            {
                esm.writeHNRefId("ID__", id);
                esm.writeHNT("COUN", count);
            }
            esm.endRecord(ESM::REC_DCOU);
        }

    private:
        std::map<ESM::RefId, int> mKillCounter;
    };

    class ConvertFACT : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::Faction faction;
            bool isDeleted = false;

            faction.load(esm, isDeleted);
            const auto& id = faction.mId;

            for (auto it = faction.mReactions.begin(); it != faction.mReactions.end(); ++it)
            {
                const auto& faction2 = it->first;
                mContext->mDialogueState.mChangedFactionReaction[id].insert(std::make_pair(faction2, it->second));
            }
        }
    };

    /// Stolen items
    class ConvertSTLN : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            std::string itemid = esm.getHNString("NAME");
            Misc::StringUtils::lowerCaseInPlace(itemid);

            while (esm.isNextSub("FNAM") || esm.isNextSub("ONAM"))
            {
                if (esm.retSubName().toString() == "FNAM")
                {
                    std::string factionid = esm.getHString();
                    mStolenItems[itemid].insert(std::make_pair(Misc::StringUtils::lowerCase(factionid), true));
                }
                else
                {
                    std::string ownerid = esm.getHString();
                    mStolenItems[itemid].insert(std::make_pair(Misc::StringUtils::lowerCase(ownerid), false));
                }
            }
        }
        void write(ESM::ESMWriter& esm) const override
        {
            ESM::StolenItems items;
            for (auto it = mStolenItems.begin(); it != mStolenItems.end(); ++it)
            {
                std::map<std::pair<ESM::RefId, bool>, int> owners;
                for (const auto& ownerIt : it->second)
                {
                    owners.insert(std::make_pair(std::make_pair(ESM::RefId::stringRefId(ownerIt.first), ownerIt.second)
                        // Since OpenMW doesn't suffer from the owner contamination bug,
                        // it needs a count argument. But for legacy savegames, we don't know
                        // this count, so must assume all items of that ID are stolen,
                        // like vanilla MW did.
                        ,
                        std::numeric_limits<int>::max()));
                }

                items.mStolenItems.insert(std::make_pair(ESM::RefId::stringRefId(it->first), owners));
            }

            esm.startRecord(ESM::REC_STLN);
            items.write(esm);
            esm.endRecord(ESM::REC_STLN);
        }

    private:
        typedef std::pair<std::string, bool> Owner; // <owner id, bool isFaction>

        std::map<std::string, std::set<Owner>> mStolenItems;
    };

    /// Each DIAL record is followed by a number of INFO records, just like in ESMs.
    /// INFO records store the IDs of seen journal, quest, and topic entries.
    /// Dialogue conversion problems:
    /// - Journal is stored in one continuous HTML markup rather than each entry separately with associated info ID.
    /// - Seen dialogue responses only store the INFO id, rather than the fulltext.
    /// - Quest stages only store the INFO id, rather than the journal entry fulltext.
    class ConvertINFO : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            INFO info;
            info.load(esm);
            info.mTopic = mContext->mCurrentDialogueRefId;
            mInfos.push_back(info);
        }
        void write(ESM::ESMWriter& esm) override
        {
            for (const auto& info : mInfos)
            {
                ESM::JournalEntry entry;
                entry.mTopic = info.mTopic;
                entry.mInfo = info.mInfo;
                entry.mActorName = info.mActorRefId;

                // Attempt to resolve actor name with data store
                if (!entry.mActorName.empty())
                {
                    if (const ESM::NPC* npc = mDataStore->get<ESM::NPC>().search(ESM::StringRefId(entry.mActorName)))
                    {
                        if (!npc->mName.empty())
                            entry.mActorName = npc->mName;
                    }
                    else if (const ESM::Creature* creature
                        = mDataStore->get<ESM::Creature>().search(ESM::StringRefId(entry.mActorName)))
                    {
                        if (!creature->mName.empty())
                            entry.mActorName = creature->mName;
                    }
                    else
                        throw std::runtime_error("Unknown imported actor ID " + entry.mActorName + " for topic "
                            + entry.mTopic.toDebugString());
                }

                if (const ESM::Dialogue* dialogue = mDataStore->get<ESM::Dialogue>().search(entry.mTopic))
                {
                    // Attempt to resolve response text with data store
                    for (const auto& infoEntry : dialogue->mInfo)
                    {
                        if (infoEntry.mId == entry.mInfo)
                        {
                            // We can't use the script interpreter because the environment is null
                            entry.mText = std::regex_replace(
                                infoEntry.mResponse, std::regex("%PCName"), mContext->mPlayerBase.mName);
                            entry.mText = std::regex_replace(
                                entry.mText, std::regex("%PCRace"), mContext->mPlayerBase.mRace.toString());
                            entry.mText = std::regex_replace(entry.mText, std::regex("%Name"), entry.mActorName);
                            break;
                        }
                    }

                    // Attempt to resolve record type with data store
                    switch (dialogue->mType)
                    {
                        case ESM::Dialogue::Journal:
                            entry.mType = ESM::JournalEntry::Type_Journal;

                            if (auto it = mContext->mJournalEntries.find(entry.mText);
                                it != mContext->mJournalEntries.end())
                            {
                                entry.mDayOfMonth = it->second.mDayOfMonth;
                                entry.mMonth = it->second.mMonth;
                                entry.mDay = it->second.mDay;
                            }
                            else
                            {
                                // We don't have a date, so default to 16 Last Seed (Day 1)
                                entry.mDayOfMonth = 16;
                                entry.mMonth = 7;
                                entry.mDay = 1;
                            }
                            break;

                        case ESM::Dialogue::Topic:
                            entry.mType = ESM::JournalEntry::Type_Topic;
                            break;

                        default:
                            throw std::runtime_error(
                                "Unrecognized dialogue record type for topic " + entry.mTopic.toDebugString());
                    }
                }
                else
                    entry.mType = ESM::JournalEntry::Type_Topic;

                mOrderedEntries.emplace_back(entry);
            }
            std::stable_sort(mOrderedEntries.begin(), mOrderedEntries.end(),
                [](const ESM::JournalEntry& a, const ESM::JournalEntry& b) { return a.mDay < b.mDay; });

            for (const auto& entry : mOrderedEntries)
            {
                esm.startRecord(ESM::REC_JOUR);
                entry.save(esm);
                esm.endRecord(ESM::REC_JOUR);

                // Journal-type entries need a matching quest-type entry in OpenMW
                if (entry.mType == ESM::JournalEntry::Type_Journal)
                {
                    ESM::JournalEntry questEntry;
                    questEntry.mTopic = entry.mTopic;
                    questEntry.mInfo = entry.mInfo;
                    questEntry.mType = ESM::JournalEntry::Type_Quest;

                    esm.startRecord(ESM::REC_JOUR);
                    questEntry.save(esm);
                    esm.endRecord(ESM::REC_JOUR);
                }
            }
        }

    private:
        std::vector<INFO> mInfos;
        std::vector<ESM::JournalEntry> mOrderedEntries;
    };

    class ConvertDIAL : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            ESM::RefId refId = esm.getHNRefId("NAME");
            mContext->mCurrentDialogueRefId = refId; // Stored for subsequent INFO records
            DIAL dial;
            dial.load(esm);
            if (dial.mIndex > 0)
                mQuestStates[refId] = dial;
        }
        void write(ESM::ESMWriter& esm) const override
        {
            for (const auto& [refId, questState] : mQuestStates)
            {
                int finished = 0;
                if (const ESM::Dialogue* dialogue = mDataStore->get<ESM::Dialogue>().search(refId))
                {
                    for (const auto& info : dialogue->mInfo)
                    {
                        if (info.mData.mJournalIndex == questState.mIndex)
                        {
                            // If this journal index is finished, the imported quest state should be also
                            finished = info.mQuestStatus == ESM::DialInfo::QuestStatus::QS_Finished ? 1 : 0;
                            break;
                        }
                    }
                }

                esm.startRecord(ESM::REC_QUES);
                ESM::QuestState state;
                state.mFinished = finished;
                state.mState = questState.mIndex;
                state.mTopic = refId;
                state.save(esm);
                esm.endRecord(ESM::REC_QUES);
            }
        }

    private:
        std::map<ESM::RefId, DIAL> mQuestStates;
    };

    class ConvertQUES : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            QUES quest;
            quest.mName = esm.getHNString("NAME");
            quest.load(esm);
        }
    };

    class ConvertJOUR : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            JOUR journal;
            journal.load(esm);

            // Strip formatting tokens and tags
            std::string cleanedText
                = std::regex_replace(journal.mText, std::regex(R"(@|#|<FONT COLOR="9F0000">|<\/FONT><BR>|<P>)"), "");

            std::istringstream stream(cleanedText);
            std::string line, currentEntryText;
            int currentHeaderDay = 0, currentHeaderDayOfMonth = 0, currentHeaderMonth = 0, lineNum = 0;

            // Load localized month names from the data store
            std::map<std::string, int> monthMap = { { getGMST("sMonthMorningstar"), 0 },
                { getGMST("sMonthSunsdawn"), 1 }, { getGMST("sMonthFirstseed"), 2 }, { getGMST("sMonthRainshand"), 3 },
                { getGMST("sMonthSecondseed"), 4 }, { getGMST("sMonthMidyear"), 5 }, { getGMST("sMonthSunsheight"), 6 },
                { getGMST("sMonthLastseed"), 7 }, { getGMST("sMonthHeartfire"), 8 }, { getGMST("sMonthFrostfall"), 9 },
                { getGMST("sMonthSunsdusk"), 10 }, { getGMST("sMonthEveningstar"), 11 } };

            std::string sDay = getGMST("sDay");
            std::regex headerPattern(R"((\d{1,2})\s+([A-Za-z']+\s?[A-Za-z]*)\s+\()" + sDay + R"(\s+(\d+)\))");

            while (std::getline(stream, line))
            {
                ++lineNum;

                // All journal entries begin with a date header line
                std::smatch matches;
                if (std::regex_match(line, matches, headerPattern))
                {
                    if (lineNum > 1)
                    {
                        // Save the current entry when we reach the next header
                        ESM::JournalEntry entry;
                        entry.mDayOfMonth = currentHeaderDayOfMonth;
                        entry.mMonth = currentHeaderMonth;
                        entry.mDay = currentHeaderDay;
                        mContext->mJournalEntries[currentEntryText] = entry;
                    }
                    currentHeaderDayOfMonth = std::stoi(matches[1].str());
                    currentHeaderMonth = monthMap[matches[2].str()];
                    currentHeaderDay = std::stoi(matches[3].str());
                    currentEntryText.clear();
                }
                // Multi-line entry text follows the date header line
                else
                {
                    // Build the entry text between the headers
                    if (!currentEntryText.empty())
                        currentEntryText += "\n";
                    currentEntryText += line;
                }
            }

            // Save the final entry
            ESM::JournalEntry lastEntry;
            lastEntry.mDayOfMonth = currentHeaderDayOfMonth;
            lastEntry.mMonth = currentHeaderMonth;
            lastEntry.mDay = currentHeaderDay;
            mContext->mJournalEntries[currentEntryText] = lastEntry;
        }
    };

    class ConvertGAME : public Converter
    {
    public:
        ConvertGAME()
            : mHasGame(false)
        {
        }

        void read(ESM::ESMReader& esm) override
        {
            mGame.load(esm);
            mHasGame = true;
        }

        int validateWeatherID(int weatherID) const
        {
            if (weatherID >= -1 && weatherID < 10)
            {
                return weatherID;
            }
            else
            {
                throw std::runtime_error("Invalid weather ID: " + std::to_string(weatherID));
            }
        }

        void write(ESM::ESMWriter& esm) const override
        {
            if (!mHasGame)
                return;
            esm.startRecord(ESM::REC_WTHR);
            ESM::WeatherState weather;
            weather.mTimePassed = 0.0f;
            weather.mFastForward = false;
            weather.mWeatherUpdateTime = mGame.mGMDT.mTimeOfNextTransition - mContext->mHour;
            weather.mTransitionFactor = 1 - (mGame.mGMDT.mWeatherTransition / 100.0f);
            weather.mCurrentWeather = validateWeatherID(mGame.mGMDT.mCurrentWeather);
            weather.mNextWeather = validateWeatherID(mGame.mGMDT.mNextWeather);
            weather.mQueuedWeather = -1;
            // TODO: Determine how ModRegion modifiers are saved in Morrowind.
            weather.save(esm);
            esm.endRecord(ESM::REC_WTHR);
        }

    private:
        bool mHasGame;
        GAME mGame;
    };

    /// Running global script
    class ConvertSCPT : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override
        {
            SCPT script;
            script.load(esm);
            ESM::GlobalScript out;
            convertSCPT(script, out);
            mScripts.push_back(std::move(out));
        }
        void write(ESM::ESMWriter& esm) const override
        {
            for (const auto& script : mScripts)
            {
                esm.startRecord(ESM::REC_GSCR);
                script.save(esm);
                esm.endRecord(ESM::REC_GSCR);
            }
        }

    private:
        std::vector<ESM::GlobalScript> mScripts;
    };

    /// Projectile converter
    class ConvertPROJ : public Converter
    {
    public:
        int getStage() const override { return 2; }
        void read(ESM::ESMReader& esm) override;
        void write(ESM::ESMWriter& esm) const override;

    private:
        void convertBaseState(ESM::BaseProjectileState& base, const PROJ::PNAM& pnam) const;
        PROJ mProj;
    };

    class ConvertSPLM : public Converter
    {
    public:
        void read(ESM::ESMReader& esm) override;
        void write(ESM::ESMWriter& esm) const override;

    private:
        SPLM mSPLM;
    };

}

#endif
