#ifndef OPENCS_VIEW_SCENERESOURCEBROWSER_H
#define OPENCS_VIEW_SCENERESOURCEBROWSER_H

#include <QFrame>

#include <string>

class QAbstractItemModel;
class QLineEdit;
class QListWidgetItem;
class QSlider;
class QLabel;
class QTimer;

namespace CSMDoc
{
    class Document;
}

namespace CSVWidget
{
    class SceneResourcePreviewListWidget;

    class SceneResourceBrowser : public QFrame
    {
        Q_OBJECT

        CSMDoc::Document& mDocument;
        QAbstractItemModel* mReferenceablesModel;
        QLineEdit* mSearchField;
        SceneResourcePreviewListWidget* mResourceList;
        QSlider* mPreviewSizeSlider;
        QLabel* mBreadcrumbLabel;
        bool mGridMode;
        std::string mCurrentCategory;
        QTimer* mPreviewUpdateTimer;

    public:
        explicit SceneResourceBrowser(CSMDoc::Document& document, QWidget* parent = nullptr);

        void toggleBrowser();
        void updateLayout();

    private slots:
        void refreshItems();
        void applyFilter();
        void scheduleVisiblePreviews();
        void updateVisiblePreviews();
        void handleItemClicked(QListWidgetItem* item);
    };
}

#endif
