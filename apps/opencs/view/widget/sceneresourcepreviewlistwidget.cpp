#include "sceneresourcepreviewlistwidget.hpp"

#include <algorithm>
#include <limits>

#include <QApplication>
#include <QCoreApplication>
#include <QDrag>
#include <QEventLoop>
#include <QHash>
#include <QImage>
#include <QListWidgetItem>
#include <QMouseEvent>
#include <QPainter>
#include <QQueue>
#include <QScopedValueRollback>
#include <QSet>
#include <QTimer>
#include <QVector>

#include <apps/opencs/model/doc/document.hpp>
#include <apps/opencs/model/world/data.hpp>
#include <apps/opencs/model/world/tablemimedata.hpp>
#include <apps/opencs/model/world/universalid.hpp>
#include <apps/opencs/view/render/previewwidget.hpp>

namespace
{
    QIcon makeTextIcon(int previewSize, const QString& text, const QColor& textColour)
    {
        QPixmap pixmap(previewSize, previewSize);
        pixmap.fill(QColor(40, 40, 40));
        QPainter painter(&pixmap);
        painter.setPen(QPen(QColor(84, 84, 84)));
        painter.drawRect(0, 0, previewSize - 1, previewSize - 1);
        painter.setPen(QPen(textColour));
        painter.drawText(pixmap.rect(), Qt::AlignCenter | Qt::TextWordWrap, text);
        return QIcon(pixmap);
    }
}

class CSVWidget::SceneResourcePreviewListWidget::ResourcePreviewCache : public QObject
{
public:
    ResourcePreviewCache(CSMDoc::Document& document, QListWidget* listWidget, QWidget* parent)
        : QObject(parent)
        , mDocument(document)
        , mListWidget(listWidget)
        , mPreviewSize(SceneResourceBrowserDefs::sMaxPreviewSize)
        , mRenderStamp(0)
    {
        mRenderTimer.setSingleShot(true);
        connect(&mRenderTimer, &QTimer::timeout, this, &ResourcePreviewCache::processNext);
        rebuildTextIcons();
    }

    void setPreviewSize(int size)
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        const int clamped = std::clamp(size, 1, sMaxPreviewSize);
        if (clamped == mPreviewSize)
            return;

        mPreviewSize = clamped;
        rebuildTextIcons();
        clearAtlas();
    }

    void updateVisibleRequests()
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        if (!mListWidget)
            return;

        const QRect viewportRect = mListWidget->viewport()->rect();
        QSet<QString> visibleKeys;

        for (int row = 0; row < mListWidget->count(); ++row)
        {
            QListWidgetItem* item = mListWidget->item(row);
            if (!item || item->isHidden())
                continue;

            const QRect itemRect = mListWidget->visualItemRect(item);
            if (!itemRect.isValid() || !itemRect.intersects(viewportRect))
                continue;

            const QString key = item->data(sPreviewRoleKey).toString();
            if (key.isEmpty())
                continue;

            visibleKeys.insert(key);
            touchEntry(key);
            applyIconForItem(*item);

            if (entryState(key) == State_Missing)
                queuePreview(key);
        }

        evictOutOfView(visibleKeys);

        if (!mRenderQueue.empty() && !mRenderTimer.isActive())
            mRenderTimer.start(0);
    }

    void clearAtlas()
    {
        mRenderQueue.clear();
        mQueued.clear();
        mEntries.clear();
        mPages.clear();
        mSlotToKey.clear();
    }

private:
    enum EntryState
    {
        State_Missing,
        State_Loading,
        State_Ready,
        State_NoPreview
    };

    struct Entry
    {
        EntryState mState = State_Missing;
        int mSlot = -1;
        quint64 mStamp = 0;
    };

    CSMDoc::Document& mDocument;
    QListWidget* mListWidget;
    int mPreviewSize;
    quint64 mRenderStamp;
    QTimer mRenderTimer;
    QHash<QString, Entry> mEntries;
    QQueue<QString> mRenderQueue;
    QSet<QString> mQueued;
    QVector<QPixmap> mPages;
    QVector<QString> mSlotToKey;
    QIcon mLoadingIcon;
    QIcon mNoPreviewIcon;
    bool mProcessing = false;

    EntryState entryState(const QString& key) const
    {
        auto it = mEntries.find(key);
        return it == mEntries.end() ? State_Missing : it->mState;
    }

    void touchEntry(const QString& key)
    {
        Entry& entry = mEntries[key];
        entry.mStamp = ++mRenderStamp;
    }

    void queuePreview(const QString& key)
    {
        if (mQueued.contains(key))
            return;

        Entry& entry = mEntries[key];
        if (entry.mState != State_Missing)
            return;

        entry.mState = State_Loading;
        mQueued.insert(key);
        mRenderQueue.enqueue(key);
    }

    void applyIconForItem(QListWidgetItem& item)
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        const QString key = item.data(sPreviewRoleKey).toString();
        const EntryState state = entryState(key);
        if (state == State_NoPreview)
        {
            item.setIcon(mNoPreviewIcon);
            return;
        }

        if (state != State_Ready)
        {
            item.setIcon(mLoadingIcon);
            return;
        }

        const Entry& entry = mEntries[key];
        item.setIcon(iconForSlot(entry.mSlot));
    }

    void evictOutOfView(const QSet<QString>& visibleKeys)
    {
        for (auto it = mEntries.begin(); it != mEntries.end(); ++it)
        {
            if (it->mState != State_Ready || visibleKeys.contains(it.key()) || it->mSlot < 0)
                continue;

            const int slot = it->mSlot;
            if (slot >= 0 && slot < mSlotToKey.size())
                mSlotToKey[slot].clear();

            it->mSlot = -1;
            it->mState = State_Missing;
        }
    }

    int slotsPerPage() const
    {
        const int cellsPerAxis = std::max(1, CSVWidget::SceneResourceBrowserDefs::sPreviewAtlasPageSize / mPreviewSize);
        return cellsPerAxis * cellsPerAxis;
    }

    QRect rectForSlot(int slotIndex) const
    {
        const int perPage = slotsPerPage();
        const int pageSlot = slotIndex % perPage;
        const int cellsPerAxis = std::max(1, CSVWidget::SceneResourceBrowserDefs::sPreviewAtlasPageSize / mPreviewSize);
        const int row = pageSlot / cellsPerAxis;
        const int col = pageSlot % cellsPerAxis;
        return QRect(col * mPreviewSize, row * mPreviewSize, mPreviewSize, mPreviewSize);
    }

    int pageForSlot(int slotIndex) const { return slotIndex / slotsPerPage(); }

    void ensurePage(int page)
    {
        while (mPages.size() <= page)
        {
            QPixmap pagePixmap(CSVWidget::SceneResourceBrowserDefs::sPreviewAtlasPageSize,
                CSVWidget::SceneResourceBrowserDefs::sPreviewAtlasPageSize);
            pagePixmap.fill(Qt::transparent);
            mPages.push_back(pagePixmap);
        }
    }

    int acquireSlot()
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        for (int i = 0; i < mSlotToKey.size(); ++i)
            if (mSlotToKey[i].isEmpty())
                return i;

        if (mSlotToKey.size() < sMaxPreviewAtlasSlots)
        {
            mSlotToKey.push_back(QString{});
            return mSlotToKey.size() - 1;
        }

        QString lruKey;
        quint64 minStamp = std::numeric_limits<quint64>::max();
        int lruSlot = -1;
        for (auto it = mEntries.begin(); it != mEntries.end(); ++it)
        {
            if (it->mState != State_Ready || it->mSlot < 0)
                continue;
            if (it->mStamp < minStamp)
            {
                minStamp = it->mStamp;
                lruKey = it.key();
                lruSlot = it->mSlot;
            }
        }

        if (lruSlot >= 0)
        {
            mEntries[lruKey].mState = State_Missing;
            mEntries[lruKey].mSlot = -1;
            mSlotToKey[lruSlot].clear();
        }

        return lruSlot;
    }

    QImage renderPreviewImage(const QString& id)
    {
        CSVRender::PreviewWidget preview(mDocument.getData(), id.toUtf8().constData(), true, mListWidget);
        preview.setAttribute(Qt::WA_DontShowOnScreen, true);
        preview.setFixedSize(mPreviewSize, mPreviewSize);
        preview.move(-10000, -10000);
        preview.show();
        preview.flagAsModified();
        QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
        const QImage image = preview.grab().toImage();
        preview.hide();

        if (image.isNull())
            return image;

        constexpr double zoomFactor = 1.2;
        const int cropWidth = std::max(1, static_cast<int>(image.width() / zoomFactor));
        const int cropHeight = std::max(1, static_cast<int>(image.height() / zoomFactor));
        const QRect cropRect((image.width() - cropWidth) / 2, (image.height() - cropHeight) / 2, cropWidth, cropHeight);
        return image.copy(cropRect).scaled(
            mPreviewSize, mPreviewSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    }

    QIcon iconForSlot(int slot) const
    {
        if (slot < 0)
            return mLoadingIcon;

        const int page = pageForSlot(slot);
        if (page < 0 || page >= mPages.size())
            return mLoadingIcon;

        return QIcon(mPages[page].copy(rectForSlot(slot)));
    }

    void storeInAtlas(const QString& key, const QImage& image)
    {
        const int slot = acquireSlot();
        if (slot < 0)
            return;

        const int page = pageForSlot(slot);
        ensurePage(page);
        const QRect targetRect = rectForSlot(slot);

        QPainter painter(&mPages[page]);
        painter.drawImage(targetRect, image.scaled(targetRect.size(), Qt::KeepAspectRatio, Qt::SmoothTransformation));

        mSlotToKey[slot] = key;
        Entry& entry = mEntries[key];
        entry.mState = State_Ready;
        entry.mSlot = slot;
        entry.mStamp = ++mRenderStamp;
    }

    void rebuildTextIcons()
    {
        mLoadingIcon = makeTextIcon(mPreviewSize, QStringLiteral("Loading"), QColor(214, 214, 214));
        mNoPreviewIcon = makeTextIcon(mPreviewSize, QStringLiteral("No Preview"), QColor(188, 188, 188));
    }

    QListWidgetItem* findItemByKey(const QString& key) const
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        if (!mListWidget)
            return nullptr;

        for (int row = 0; row < mListWidget->count(); ++row)
        {
            QListWidgetItem* item = mListWidget->item(row);
            if (item && item->data(sPreviewRoleKey).toString() == key)
                return item;
        }

        return nullptr;
    }

    void processNext()
    {
        using namespace CSVWidget::SceneResourceBrowserDefs;

        if (!mListWidget)
            return;
        if (mProcessing)
            return;

        QScopedValueRollback<bool> processingGuard(mProcessing, true);

        while (!mRenderQueue.isEmpty())
        {
            const QString key = mRenderQueue.dequeue();
            mQueued.remove(key);

            QListWidgetItem* item = findItemByKey(key);
            if (!item || item->isHidden())
                continue;

            const QRect itemRect = mListWidget->visualItemRect(item);
            if (!itemRect.isValid() || !itemRect.intersects(mListWidget->viewport()->rect()))
                continue;

            const QString id = item->data(sPreviewRoleId).toString();
            const QString mesh = item->data(sPreviewRoleMesh).toString().trimmed();
            auto applyIconByKey = [this, &key](const QIcon& icon) {
                if (QListWidgetItem* currentItem = findItemByKey(key))
                    currentItem->setIcon(icon);
            };

            if (mesh.isEmpty())
            {
                Entry& entry = mEntries[key];
                entry.mState = State_NoPreview;
                entry.mSlot = -1;
                entry.mStamp = ++mRenderStamp;
                applyIconByKey(mNoPreviewIcon);
            }
            else
            {
                const QImage image = renderPreviewImage(id);
                if (image.isNull())
                {
                    Entry& entry = mEntries[key];
                    entry.mState = State_NoPreview;
                    entry.mSlot = -1;
                    entry.mStamp = ++mRenderStamp;
                    applyIconByKey(mNoPreviewIcon);
                }
                else
                {
                    storeInAtlas(key, image);
                    if (mEntries.contains(key))
                        applyIconByKey(iconForSlot(mEntries[key].mSlot));
                }
            }

            mRenderTimer.start(0);
            return;
        }
    }
};

CSVWidget::SceneResourcePreviewListWidget::SceneResourcePreviewListWidget(CSMDoc::Document& document, QWidget* parent)
    : QListWidget(parent)
    , mDocument(document)
    , mDragStartPos(-1, -1)
    , mDragItem(nullptr)
    , mPreviewCache(new ResourcePreviewCache(document, this, this))
{
}

CSVWidget::SceneResourcePreviewListWidget::~SceneResourcePreviewListWidget()
{
    delete mPreviewCache;
}

void CSVWidget::SceneResourcePreviewListWidget::setPreviewSize(int size)
{
    mPreviewCache->setPreviewSize(size);
}

void CSVWidget::SceneResourcePreviewListWidget::updateVisiblePreviewRequests()
{
    mPreviewCache->updateVisibleRequests();
}

void CSVWidget::SceneResourcePreviewListWidget::clearPreviewAtlas()
{
    mPreviewCache->clearAtlas();
}

QMimeData* CSVWidget::SceneResourcePreviewListWidget::mimeData(const QList<QListWidgetItem*>& items) const
{
    using namespace CSVWidget::SceneResourceBrowserDefs;

    std::vector<CSMWorld::UniversalId> ids;
    ids.reserve(items.size());

    for (const QListWidgetItem* item : items)
    {
        if (!item)
            continue;

        const CSMWorld::UniversalId::Type type
            = static_cast<CSMWorld::UniversalId::Type>(item->data(sPreviewRoleType).toInt());
        const std::string id = item->data(sPreviewRoleId).toString().toUtf8().constData();
        const int kind = item->data(sPreviewRoleKind).toInt();

        if (kind != ItemKind_Resource || !CSMWorld::TableMimeData::isReferencable(type) || id.empty())
            continue;

        ids.emplace_back(type, id);
    }

    if (ids.empty())
        return nullptr;

    return new CSMWorld::TableMimeData(ids, mDocument);
}

void CSVWidget::SceneResourcePreviewListWidget::mousePressEvent(QMouseEvent* event)
{
    using namespace CSVWidget::SceneResourceBrowserDefs;

    if (event->button() == Qt::LeftButton)
    {
        mDragStartPos = event->position().toPoint();
        QListWidgetItem* item = itemAt(mDragStartPos);
        mDragItem = (item && item->data(sPreviewRoleKind).toInt() == ItemKind_Resource) ? item : nullptr;
    }
    else
        mDragItem = nullptr;

    QListWidget::mousePressEvent(event);
}

void CSVWidget::SceneResourcePreviewListWidget::mouseMoveEvent(QMouseEvent* event)
{
    if (!(event->buttons() & Qt::LeftButton))
    {
        QListWidget::mouseMoveEvent(event);
        return;
    }

    if (mDragStartPos.x() < 0 || mDragStartPos.y() < 0
        || (event->position().toPoint() - mDragStartPos).manhattanLength() < QApplication::startDragDistance())
    {
        QListWidget::mouseMoveEvent(event);
        return;
    }

    if (mDragItem)
    {
        QList<QListWidgetItem*> dragItems;
        dragItems.append(mDragItem);
        if (QMimeData* mimeDataObject = mimeData(dragItems))
        {
            auto* drag = new QDrag(this);
            drag->setMimeData(mimeDataObject);
            drag->exec(Qt::CopyAction);
        }

        mDragStartPos = QPoint(-1, -1);
        mDragItem = nullptr;
        return;
    }

    QListWidget::mouseMoveEvent(event);
}

void CSVWidget::SceneResourcePreviewListWidget::mouseReleaseEvent(QMouseEvent* event)
{
    if (!(event->buttons() & Qt::LeftButton))
    {
        mDragStartPos = QPoint(-1, -1);
        mDragItem = nullptr;
    }

    QListWidget::mouseReleaseEvent(event);
}
