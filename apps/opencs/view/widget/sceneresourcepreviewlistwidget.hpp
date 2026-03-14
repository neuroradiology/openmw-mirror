#ifndef OPENCS_VIEW_SCENERESOURCEPREVIEWLISTWIDGET_H
#define OPENCS_VIEW_SCENERESOURCEPREVIEWLISTWIDGET_H

#include <QListWidget>
#include <QPoint>
#include <QtCore/qnamespace.h>

class QMimeData;
class QMouseEvent;

namespace CSMDoc
{
    class Document;
}

namespace CSVWidget
{
    namespace SceneResourceBrowserDefs
    {
        constexpr int sMaxPreviewSize = 200;
        constexpr int sPreviewAtlasPageSize = 1024;
        constexpr int sMaxPreviewAtlasSlots = 256;

        constexpr int sPreviewRoleType = Qt::UserRole;
        constexpr int sPreviewRoleId = Qt::UserRole + 1;
        constexpr int sPreviewRoleSearch = Qt::UserRole + 2;
        constexpr int sPreviewRoleMesh = Qt::UserRole + 3;
        constexpr int sPreviewRoleKey = Qt::UserRole + 4;
        constexpr int sPreviewRoleKind = Qt::UserRole + 5;
        constexpr int sPreviewRoleCategory = Qt::UserRole + 6;

        enum ResourceItemKind
        {
            ItemKind_Folder = 0,
            ItemKind_Resource = 1,
            ItemKind_Back = 2
        };
    }

    class SceneResourcePreviewListWidget : public QListWidget
    {
    public:
        explicit SceneResourcePreviewListWidget(CSMDoc::Document& document, QWidget* parent = nullptr);
        ~SceneResourcePreviewListWidget() override;

        void setPreviewSize(int size);
        void updateVisiblePreviewRequests();
        void clearPreviewAtlas();

    protected:
        QMimeData* mimeData(const QList<QListWidgetItem*>& items) const override;
        void mousePressEvent(QMouseEvent* event) override;
        void mouseMoveEvent(QMouseEvent* event) override;
        void mouseReleaseEvent(QMouseEvent* event) override;

    private:
        class ResourcePreviewCache;

        CSMDoc::Document& mDocument;
        QPoint mDragStartPos;
        QListWidgetItem* mDragItem;
        ResourcePreviewCache* mPreviewCache;
    };
}

#endif
