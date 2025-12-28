#include "infocollection.hpp"

#include <algorithm>
#include <memory>
#include <stdexcept>
#include <string>
#include <utility>

#include "components/debug/debuglog.hpp"
#include "components/esm3/infoorder.hpp"
#include "components/esm3/loaddial.hpp"
#include "components/esm3/loadinfo.hpp"

#include "collection.hpp"
#include "info.hpp"

namespace CSMWorld
{
    namespace
    {
        std::string_view getInfoTopicId(const ESM::RefId& infoId)
        {
            return parseInfoRefId(infoId).first;
        }

        template <typename TElement>
        std::vector<TElement> LongestCommonSubsequence(
            const std::vector<TElement>& initialRefIdOrder, const std::vector<TElement>& currentRefIdOrder)
        {
            size_t initialRefIdOrderSize = initialRefIdOrder.size();
            size_t currentRefIdOrderSize = currentRefIdOrder.size();
            std::vector<TElement> lcs;
            
            if (initialRefIdOrderSize <= 0 || currentRefIdOrderSize <= 0)
                return lcs;

            // trimming bounds
            size_t start_index = 0;
            size_t initialOrderEndIndex = initialRefIdOrderSize - 1;
            size_t currentOrderEndIndex = currentRefIdOrderSize - 1;

            while (initialRefIdOrder[start_index] == currentRefIdOrder[start_index])
            {
                start_index++;

                if (start_index >= initialRefIdOrderSize)
                    return initialRefIdOrder;
                if (start_index >= currentRefIdOrderSize)
                    return currentRefIdOrder;
            }
            while (initialRefIdOrder[initialOrderEndIndex] == currentRefIdOrder[currentOrderEndIndex])
            {
                initialOrderEndIndex--;
                currentOrderEndIndex--;

                if (initialOrderEndIndex == 0)
                    return initialRefIdOrder;
                if (currentOrderEndIndex == 0)
                    return currentRefIdOrder;
            }

            size_t initialRefIdOrderTrimmedSize = initialOrderEndIndex - start_index + 1;
            size_t currentRefIdOrderTrimmedSize = currentOrderEndIndex - start_index + 1;

            // Actual LCS calc
            std::vector<std::vector<std::vector<TElement>>> memoizedGrid(initialRefIdOrderTrimmedSize + 1,
                std::vector<std::vector<TElement>>(currentRefIdOrderTrimmedSize + 1, std::vector<TElement>()));

            for (size_t i = 1; i <= initialRefIdOrderTrimmedSize; ++i)
            {
                for (size_t j = 1; j <= currentRefIdOrderTrimmedSize; ++j)
                {
                    if (initialRefIdOrder[start_index + i - 1] == currentRefIdOrder[start_index + j - 1])
                    {
                        auto v = memoizedGrid[i - 1][j - 1];
                        v.push_back(initialRefIdOrder[start_index + i - 1]);
                        memoizedGrid[i][j] = v;
                    }
                    else
                    {
                        auto v1 = memoizedGrid[i - 1][j];
                        auto v2 = memoizedGrid[i][j - 1];
                        memoizedGrid[i][j] = v1.size() >= v2.size() ? v1 : v2;
                    }
                }
            }

            // front trim
            for (size_t i = 0; i < start_index; ++i)
                lcs.push_back(initialRefIdOrder[i]);
            // examined area
            std::vector<TElement> memoizedVec = memoizedGrid[initialRefIdOrderTrimmedSize][currentRefIdOrderTrimmedSize];
            for (size_t i = 0; i < memoizedVec.size(); ++i)
                lcs.push_back(memoizedVec[i]);
            // back trim
            for (size_t i = initialOrderEndIndex + 1; i < initialRefIdOrderSize; ++i)
                lcs.push_back(initialRefIdOrder[i]);

            return lcs;
        }

        bool contains(const std::vector<ESM::RefId> v, const ESM::RefId id)
        {
            return std::find(v.begin(), v.end(), id) != v.end();
        }
    }

    ESM::RefId makeCompositeInfoRefId(const ESM::RefId& topicId, const ESM::RefId& infoId)
    {
        return ESM::RefId::stringRefId(topicId.getRefIdString() + '#' + infoId.getRefIdString());
    }
}

void CSMWorld::InfoCollection::load(const Info& value, bool base)
{
    const int index = searchId(value.mId);

    if (index == -1)
    {
        // new record
        auto record = std::make_unique<Record<Info>>();
        record->mState = base ? RecordBase::State_BaseOnly : RecordBase::State_ModifiedOnly;
        (base ? record->mBase : record->mModified) = value;

        insertRecord(std::move(record), getSize());
    }
    else
    {
        // old record
        auto record = std::make_unique<Record<Info>>(getRecord(index));

        if (base)
            record->mBase = value;
        else
            record->setModified(value);

        setRecord(index, std::move(record));
    }
}

void CSMWorld::InfoCollection::load(
    ESM::ESMReader& reader, bool base, const ESM::Dialogue& dialogue, InfoOrderByTopic& infoOrders)
{
    Info info;
    bool isDeleted = false;

    info.load(reader, isDeleted);

    const ESM::RefId id = makeCompositeInfoRefId(dialogue.mId, info.mId);

    if (isDeleted)
    {
        const int index = searchId(id);

        if (index == -1)
        {
            Log(Debug::Warning) << "Trying to delete absent info \"" << info.mId << "\" from topic \"" << dialogue.mId
                                << "\"";
            return;
        }

        if (base)
        {
            infoOrders.at(dialogue.mId).removeInfo(info.mId);
            removeRows(index, 1);
            return;
        }

        auto record = std::make_unique<Record<Info>>(getRecord(index));
        record->mState = RecordBase::State_Deleted;
        setRecord(index, std::move(record));

        return;
    }

    info.mTopicId = dialogue.mId;
    info.mOriginalId = info.mId;
    info.mId = id;

    load(info, base);

    infoOrders[dialogue.mId].insertInfo(OrderedInfo(info), isDeleted);
}

void CSMWorld::InfoCollection::sort(const InfoOrderByTopic& infoOrders)
{
    std::vector<int> order;
    order.reserve(getSize());
    for (const auto& [topicId, infoOrder] : infoOrders)
    {
        std::vector<ESM::RefId> topicInfos;
        for (const OrderedInfo& info : infoOrder.getOrderedInfo())
        {
            order.push_back(getIndex(makeCompositeInfoRefId(topicId, info.mId)));
            topicInfos.push_back(makeCompositeInfoRefId(topicId, info.mId));
        }
        mOriginalTopicOrder.insert({ topicId, topicInfos });
    }
    reorderRowsImp(order);
}

CSMWorld::InfosRecordPtrByTopic CSMWorld::InfoCollection::getInfosByTopic() const
{
    InfosRecordPtrByTopic result;
    for (const std::unique_ptr<Record<Info>>& record : getRecords())
        result[record->get().mTopicId].push_back(record.get());
    return result;
}

int CSMWorld::InfoCollection::getAppendIndex(const ESM::RefId& id, UniversalId::Type /*type*/) const
{
    const auto lessByTopicId
        = [](std::string_view lhs, const std::unique_ptr<Record<Info>>& rhs) { return lhs < rhs->get().mTopicId; };
    const auto it = std::upper_bound(getRecords().begin(), getRecords().end(), getInfoTopicId(id), lessByTopicId);
    return static_cast<int>(it - getRecords().begin());
}

bool CSMWorld::InfoCollection::reorderRows(
    int baseIndex, const std::vector<int>& newOrder, std::vector<int>& affectedIndicies)
{
    const int lastIndex = baseIndex + static_cast<int>(newOrder.size()) - 1;

    if (lastIndex >= getSize())
        return false;

    auto firstRecordId = getRecord(baseIndex).get().mTopicId;
    if (firstRecordId != getRecord(lastIndex).get().mTopicId)
        return false;

    if (reorderRowsImp(baseIndex, newOrder))
    {
        checkForReorder(firstRecordId, affectedIndicies);
        return true;
    }
    return false;
}

bool CSMWorld::InfoCollection::reorderRecord(
    const ESM::RefId& id, bool coerceToOriginalOrder, std::vector<int>& affectedIndicies)
{
    auto currentIndex = getIndex(id);
    auto& recordInfo = getRecord(currentIndex).get();
    auto topicId = recordInfo.mTopicId;
    auto moveToIndex = -1;

    if (coerceToOriginalOrder)
    {
        std::vector<ESM::RefId> initialOrderById = mOriginalTopicOrder.at(topicId);
        if (initialOrderById.size() == 0)
            return false;

        std::vector<ESM::RefId> currentOrderById;
        for (auto& record : getRecords())
            if (record->get().mTopicId == topicId)
                currentOrderById.push_back(record->get().mId);
        if (currentOrderById.size() == 0)
            return false;

        auto longestCommonSubsequence = LongestCommonSubsequence<ESM::RefId>(initialOrderById, currentOrderById);

        ESM::RefId lastOrderedRefId;
        for (const auto initialOrderId : initialOrderById)
        {
            if (id == initialOrderId)
                break;

            if (contains(longestCommonSubsequence, initialOrderId))
                lastOrderedRefId = initialOrderId;
        }

        moveToIndex = lastOrderedRefId.empty() ? searchId(longestCommonSubsequence.at(0)) : searchId(lastOrderedRefId);
    }
    else
    {
        moveToIndex = searchId(makeCompositeInfoRefId(topicId, recordInfo.mPrev));
        if (moveToIndex == -1)
            moveToIndex = searchId(makeCompositeInfoRefId(topicId, recordInfo.mNext));
        else if (moveToIndex < currentIndex)
            moveToIndex++;
    }

    auto size = std::abs(currentIndex - moveToIndex) + 1;
    if (size == 1)
        return false;

    std::vector<int> newOrder(size);
    int startIndex = currentIndex < moveToIndex ? currentIndex : moveToIndex;
    int offset = currentIndex < moveToIndex ? size - 1 : 1;

    for (int i = 0; i < size; ++i)
        newOrder[i] = (offset + i) % size;

    return reorderRows(startIndex, newOrder, affectedIndicies);
}

void CSMWorld::InfoCollection::checkForReorder(ESM::RefId topicId, std::vector<int>& affectedIndices)
{
    // 1. get infos in topic, initially
    // 2. get infos in topic currently
    // 3. determine "proper" order
    // 4. mark ordered and unordered records

    // 1.
    std::vector<ESM::RefId> initialOrderById = mOriginalTopicOrder.at(topicId);
    if (initialOrderById.size() == 0)
        return;

    // 2.
    auto& records = getRecords();
    std::vector<ESM::RefId> currentOrderById;
    for (auto& record : records)
        if (record->get().mTopicId == topicId)
            currentOrderById.push_back(record->get().mId);

    if (currentOrderById.size() == 0)
        return;

    // 3.
    // find Longest Common Subsequence between both lists
    // mark records not in the LCS as reordered
    // ignore new records* (we are allowed to ignore new records for now, since we are using reordering as a state)
    auto longestCommonSubsequence = LongestCommonSubsequence(initialOrderById, currentOrderById);

    // 4.
    for (auto id : currentOrderById)
    {
        size_t index = getIndex(id);
        auto& record = records.at(index);
        auto recordData = record->get();
        if (contains(longestCommonSubsequence, recordData.mId))
        {
            // clear reordered
            auto currentRecordCopy = recordData;
            auto recordBaseCopy = record->getBase();
            currentRecordCopy.mPrev = recordBaseCopy.mPrev;
            currentRecordCopy.mNext = recordBaseCopy.mNext;
            record->clearReordered(currentRecordCopy);
        }
        else
        {
            auto currentRecordCopy = recordData;
            // find new next/prev
            if (index > 0)
            {
                auto& curPrevRecordData = records.at(index - 1)->get();
                if (curPrevRecordData.mTopicId == recordData.mTopicId)
                    currentRecordCopy.mPrev = curPrevRecordData.mOriginalId;
            }

            if (index < records.size() - 1)
            {
                auto& curNextRecordData = records.at(index + 1)->get();
                if (curNextRecordData.mTopicId == recordData.mTopicId)
                    currentRecordCopy.mNext = curNextRecordData.mOriginalId;
            }

            record->setReordered(currentRecordCopy);
        }

        affectedIndices.push_back(static_cast<int>(index));
    }
}
