#include "sceneresourcebrowser.hpp"

#include <algorithm>

#include <QAbstractItemView>
#include <QCheckBox>
#include <QHBoxLayout>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QPainter>
#include <QScrollBar>
#include <QSlider>
#include <QTimer>
#include <QVBoxLayout>

#include <apps/opencs/model/doc/document.hpp>
#include <apps/opencs/model/world/columns.hpp>
#include <apps/opencs/model/world/data.hpp>
#include <apps/opencs/model/world/idtablebase.hpp>
#include <apps/opencs/model/world/record.hpp>
#include <apps/opencs/model/world/tablemimedata.hpp>
#include <apps/opencs/model/world/universalid.hpp>

#include "sceneresourcepreviewlistwidget.hpp"

namespace
{
    using namespace CSVWidget::SceneResourceBrowserDefs;

    constexpr int sResourceBrowserMaxHeight = 360;
    constexpr int sResourceBrowserMinHeight = 220;
    constexpr int sPreviewUpdateDebounceMs = 120;
    constexpr int sGridCellExtraSize = 34;

    struct ResourceCategory
    {
        const char* mKey;
        const char* mLabel;
    };

    constexpr ResourceCategory sResourceCategories[] = {
        { "static", "Static" },
        { "npc", "NPCs" },
        { "creature", "Creatures" },
        { "item", "Items" },
        { "container", "Containers" },
        { "door", "Doors" },
        { "activator", "Activators" },
        { "leveled", "Levelled Lists" },
        { "other", "Other" },
    };

    std::string categoryKeyForType(CSMWorld::UniversalId::Type type)
    {
        switch (type)
        {
            case CSMWorld::UniversalId::Type_Static:
                return "static";
            case CSMWorld::UniversalId::Type_Npc:
                return "npc";
            case CSMWorld::UniversalId::Type_Creature:
                return "creature";
            case CSMWorld::UniversalId::Type_Weapon:
            case CSMWorld::UniversalId::Type_Armor:
            case CSMWorld::UniversalId::Type_Clothing:
            case CSMWorld::UniversalId::Type_Book:
            case CSMWorld::UniversalId::Type_Potion:
            case CSMWorld::UniversalId::Type_Ingredient:
            case CSMWorld::UniversalId::Type_Light:
            case CSMWorld::UniversalId::Type_Lockpick:
            case CSMWorld::UniversalId::Type_Probe:
            case CSMWorld::UniversalId::Type_Repair:
            case CSMWorld::UniversalId::Type_Apparatus:
            case CSMWorld::UniversalId::Type_Miscellaneous:
                return "item";
            case CSMWorld::UniversalId::Type_Container:
                return "container";
            case CSMWorld::UniversalId::Type_Door:
                return "door";
            case CSMWorld::UniversalId::Type_Activator:
                return "activator";
            case CSMWorld::UniversalId::Type_CreatureLevelledList:
            case CSMWorld::UniversalId::Type_ItemLevelledList:
                return "leveled";
            default:
                return "other";
        }
    }

    QString categoryLabel(const std::string& key)
    {
        for (const auto& category : sResourceCategories)
            if (key == category.mKey)
                return QString::fromUtf8(category.mLabel);

        return QString::fromUtf8("Other");
    }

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

CSVWidget::SceneResourceBrowser::SceneResourceBrowser(CSMDoc::Document& document, QWidget* parent)
    : QFrame(parent)
    , mDocument(document)
    , mReferenceablesModel(document.getData().getTableModel(CSMWorld::UniversalId::Type_Referenceables))
    , mSearchField(nullptr)
    , mResourceList(nullptr)
    , mPreviewSizeSlider(nullptr)
    , mBreadcrumbLabel(nullptr)
    , mGridMode(true)
    , mPreviewUpdateTimer(nullptr)
{
    setObjectName(QStringLiteral("resourceBrowserPanel"));
    setVisible(false);
    setStyleSheet(
        "QFrame#resourceBrowserPanel {"
        "background-color: rgba(20, 20, 20, 235);"
        "border: 1px solid rgb(95, 95, 95);"
        "border-radius: 6px; }");

    auto* panelLayout = new QVBoxLayout(this);
    panelLayout->setContentsMargins(10, 10, 10, 10);
    panelLayout->setSpacing(8);

    auto* controlsLayout = new QHBoxLayout;
    controlsLayout->setSpacing(8);
    panelLayout->addLayout(controlsLayout);

    mSearchField = new QLineEdit(this);
    mSearchField->setClearButtonEnabled(true);
    mSearchField->setPlaceholderText(QStringLiteral("Search objects..."));
    controlsLayout->addWidget(mSearchField, 1);

    mBreadcrumbLabel = new QLabel(QStringLiteral("Objects"), this);
    mBreadcrumbLabel->setStyleSheet("color: rgb(205, 205, 205);");
    mBreadcrumbLabel->setTextFormat(Qt::RichText);
    mBreadcrumbLabel->setTextInteractionFlags(Qt::LinksAccessibleByMouse);
    mBreadcrumbLabel->setOpenExternalLinks(false);
    controlsLayout->addWidget(mBreadcrumbLabel, 0);

    auto* gridToggle = new QCheckBox(QStringLiteral("Grid"), this);
    gridToggle->setChecked(mGridMode);
    controlsLayout->addWidget(gridToggle, 0);

    controlsLayout->addWidget(new QLabel(QStringLiteral("Preview"), this), 0);

    mPreviewSizeSlider = new QSlider(Qt::Horizontal, this);
    mPreviewSizeSlider->setRange(48, sMaxPreviewSize);
    mPreviewSizeSlider->setValue(96);
    controlsLayout->addWidget(mPreviewSizeSlider, 0);

    mResourceList = new CSVWidget::SceneResourcePreviewListWidget(mDocument, this);
    mResourceList->setSelectionMode(QAbstractItemView::NoSelection);
    mResourceList->setDragEnabled(true);
    mResourceList->setDragDropMode(QAbstractItemView::DragOnly);
    mResourceList->setDefaultDropAction(Qt::CopyAction);
    mResourceList->setResizeMode(QListView::Adjust);
    mResourceList->setMovement(QListView::Static);
    mResourceList->setSelectionRectVisible(false);
    mResourceList->setSpacing(1);
    mResourceList->setStyleSheet("QListWidget { padding: 16px; }");
    panelLayout->addWidget(mResourceList, 1);

    mResourceList->setPreviewSize(mPreviewSizeSlider->value());
    mPreviewUpdateTimer = new QTimer(this);
    mPreviewUpdateTimer->setSingleShot(true);
    mPreviewUpdateTimer->setInterval(sPreviewUpdateDebounceMs);
    connect(mPreviewUpdateTimer, &QTimer::timeout, this, &SceneResourceBrowser::updateVisiblePreviews);

    connect(mSearchField, &QLineEdit::textChanged, this, &SceneResourceBrowser::applyFilter);
    connect(mResourceList, &QListWidget::itemClicked, this, &SceneResourceBrowser::handleItemClicked);
    connect(mBreadcrumbLabel, &QLabel::linkActivated, this, [this](const QString&) {
        mCurrentCategory.clear();
        mSearchField->clear();
        refreshItems();
    });
    connect(gridToggle, &QCheckBox::toggled, this, [this](bool checked) {
        mGridMode = checked;
        updateLayout();
    });
    connect(mPreviewSizeSlider, &QSlider::valueChanged, this, [this](int) {
        mResourceList->setPreviewSize(mPreviewSizeSlider->value());
        updateLayout();
    });
    connect(mResourceList->verticalScrollBar(), &QScrollBar::valueChanged, this,
        [this](int) { scheduleVisiblePreviews(); });
    connect(mResourceList->horizontalScrollBar(), &QScrollBar::valueChanged, this,
        [this](int) { scheduleVisiblePreviews(); });

    connect(mReferenceablesModel, &QAbstractItemModel::modelReset, this, &SceneResourceBrowser::refreshItems);
    connect(mReferenceablesModel, &QAbstractItemModel::dataChanged, this,
        [this](const QModelIndex&, const QModelIndex&, const QList<int>&) { refreshItems(); });
    connect(mReferenceablesModel, &QAbstractItemModel::rowsInserted, this,
        [this](const QModelIndex&, int, int) { refreshItems(); });
    connect(mReferenceablesModel, &QAbstractItemModel::rowsRemoved, this,
        [this](const QModelIndex&, int, int) { refreshItems(); });

    refreshItems();
    updateLayout();
}

void CSVWidget::SceneResourceBrowser::toggleBrowser()
{
    if (isVisible())
    {
        hide();
        return;
    }

    mCurrentCategory.clear();
    mSearchField->clear();
    refreshItems();
    updateLayout();
    show();
    raise();
    mSearchField->setFocus();
    mSearchField->selectAll();
}

void CSVWidget::SceneResourceBrowser::updateLayout()
{
    QWidget* p = parentWidget();
    if (!p || !mResourceList || !mPreviewSizeSlider)
        return;

    const int maxHeight = std::max(1, std::min(p->height(), sResourceBrowserMaxHeight));
    int panelHeight = std::clamp(p->height() / 3, sResourceBrowserMinHeight, maxHeight);
    panelHeight = std::min(panelHeight, p->height());
    setGeometry(0, p->height() - panelHeight, p->width(), panelHeight);

    const int previewSize = mPreviewSizeSlider->value();
    mResourceList->setIconSize(QSize(previewSize, previewSize));
    mResourceList->setViewMode(mGridMode ? QListView::IconMode : QListView::ListMode);
    mResourceList->setWordWrap(mGridMode);

    if (mGridMode)
    {
        mResourceList->setGridSize(QSize(previewSize + sGridCellExtraSize, previewSize + sGridCellExtraSize));
        mResourceList->setFlow(QListView::LeftToRight);
        mResourceList->setWrapping(true);
    }
    else
    {
        mResourceList->setGridSize(QSize());
        mResourceList->setFlow(QListView::TopToBottom);
        mResourceList->setWrapping(false);
    }

    updateVisiblePreviews();
}

void CSVWidget::SceneResourceBrowser::refreshItems()
{
    if (!mResourceList || !mReferenceablesModel)
        return;

    CSMWorld::IdTableBase* table = dynamic_cast<CSMWorld::IdTableBase*>(mReferenceablesModel);
    if (!table)
        return;

    const int idColumn = table->findColumnIndex(CSMWorld::Columns::ColumnId_Id);
    const int typeColumn = table->findColumnIndex(CSMWorld::Columns::ColumnId_RecordType);
    const int stateColumn = table->searchColumnIndex(CSMWorld::Columns::ColumnId_Modification);
    const int nameColumn = table->searchColumnIndex(CSMWorld::Columns::ColumnId_Name);
    const int meshColumn = table->searchColumnIndex(CSMWorld::Columns::ColumnId_Model);

    mResourceList->clear();
    mResourceList->clearPreviewAtlas();

    const QIcon folderIcon = makeTextIcon(sMaxPreviewSize, QStringLiteral("Folder"), QColor(224, 224, 224));
    const QIcon backIcon = makeTextIcon(sMaxPreviewSize, QStringLiteral("Back"), QColor(224, 224, 224));

    struct ResourceRow
    {
        CSMWorld::UniversalId::Type mType;
        QString mId;
        QString mName;
        QString mMesh;
        std::string mCategory;
    };
    std::vector<ResourceRow> resources;

    const int rows = table->rowCount();
    for (int row = 0; row < rows; ++row)
    {
        if (stateColumn >= 0)
        {
            const int state = table->data(table->index(row, stateColumn)).toInt();
            if (state == CSMWorld::RecordBase::State_Deleted || state == CSMWorld::RecordBase::State_Erased)
                continue;
        }

        const auto type = static_cast<CSMWorld::UniversalId::Type>(table->data(table->index(row, typeColumn)).toInt());
        if (!CSMWorld::TableMimeData::isReferencable(type))
            continue;

        const QString id = table->data(table->index(row, idColumn)).toString();
        if (id.isEmpty())
            continue;

        const QString displayName
            = (nameColumn >= 0) ? table->data(table->index(row, nameColumn)).toString() : QString{};
        const QString meshPath = (meshColumn >= 0) ? table->data(table->index(row, meshColumn)).toString() : QString{};
        const std::string category = categoryKeyForType(type);

        resources.push_back(ResourceRow{ type, id, displayName, meshPath, category });
    }

    const bool rootView = mCurrentCategory.empty();
    if (rootView)
    {
        for (const auto& category : sResourceCategories)
        {
            const QString categoryKey = QString::fromUtf8(category.mKey);
            const QString label = QString::fromUtf8(category.mLabel);
            auto* folderItem = new QListWidgetItem(folderIcon, label);
            folderItem->setData(sPreviewRoleKind, ItemKind_Folder);
            folderItem->setData(sPreviewRoleCategory, categoryKey);
            folderItem->setData(
                sPreviewRoleSearch, categoryKey + QStringLiteral(" ") + QString::fromUtf8(category.mLabel).toLower());
            folderItem->setFlags(Qt::ItemIsEnabled);
            mResourceList->addItem(folderItem);
        }
    }
    else
    {
        auto* backItem = new QListWidgetItem(backIcon, QStringLiteral("< Back"));
        backItem->setData(sPreviewRoleKind, ItemKind_Back);
        backItem->setData(sPreviewRoleSearch, QStringLiteral("back"));
        backItem->setFlags(Qt::ItemIsEnabled);
        mResourceList->addItem(backItem);

        for (const ResourceRow& resource : resources)
        {
            if (resource.mCategory != mCurrentCategory)
                continue;

            const QString key = QString::number(static_cast<int>(resource.mType)) + QStringLiteral(":") + resource.mId;

            QString itemLabel = resource.mId;
            if (!resource.mName.isEmpty())
                itemLabel += QStringLiteral("\n") + resource.mName;

            auto* item = new QListWidgetItem(itemLabel);
            item->setData(sPreviewRoleKind, ItemKind_Resource);
            item->setData(sPreviewRoleType, static_cast<int>(resource.mType));
            item->setData(sPreviewRoleId, resource.mId);
            item->setData(sPreviewRoleSearch, (resource.mId + QStringLiteral(" ") + resource.mName).toLower());
            item->setData(sPreviewRoleMesh, resource.mMesh);
            item->setData(sPreviewRoleKey, key);
            item->setToolTip(itemLabel);
            item->setFlags(Qt::ItemIsEnabled | Qt::ItemIsSelectable | Qt::ItemIsDragEnabled);
            mResourceList->addItem(item);
        }
    }

    mBreadcrumbLabel->setText(rootView
            ? QStringLiteral("Objects")
            : QStringLiteral("<a href=\"root\" style=\"color:#cfcfcf; text-decoration:none;\">Objects</a> / ")
                + categoryLabel(mCurrentCategory));
    applyFilter();
    updateVisiblePreviews();
}

void CSVWidget::SceneResourceBrowser::applyFilter()
{
    if (!mResourceList || !mSearchField)
        return;

    const QString text = mSearchField->text().trimmed().toLower();
    for (int row = 0; row < mResourceList->count(); ++row)
    {
        QListWidgetItem* item = mResourceList->item(row);
        const QString haystack = item->data(sPreviewRoleSearch).toString();
        const int kind = item->data(sPreviewRoleKind).toInt();
        if (kind == ItemKind_Back)
            item->setHidden(false);
        else
            item->setHidden(!text.isEmpty() && !haystack.contains(text));
    }

    updateVisiblePreviews();
}

void CSVWidget::SceneResourceBrowser::updateVisiblePreviews()
{
    if (!isVisible() || !mResourceList)
        return;

    mResourceList->updateVisiblePreviewRequests();
}

void CSVWidget::SceneResourceBrowser::scheduleVisiblePreviews()
{
    if (!isVisible() || !mPreviewUpdateTimer)
        return;

    mPreviewUpdateTimer->start();
}

void CSVWidget::SceneResourceBrowser::handleItemClicked(QListWidgetItem* item)
{
    if (!item)
        return;

    const int kind = item->data(sPreviewRoleKind).toInt();
    if (kind == ItemKind_Folder)
    {
        mCurrentCategory = item->data(sPreviewRoleCategory).toString().toUtf8().constData();
        mSearchField->clear();
        refreshItems();
    }
    else if (kind == ItemKind_Back)
    {
        mCurrentCategory.clear();
        mSearchField->clear();
        refreshItems();
    }
}
