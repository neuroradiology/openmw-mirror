#include "resizeablemessagebox.hpp"

#include <QHBoxLayout>
#include <QStyle>
#include <QVBoxLayout>

CustomQt::ResizableMessageBox::ResizableMessageBox(QWidget* parent)
    : QDialog(parent)
    , mIconLabel(new QLabel(this))
    , mTextLabel(new QLabel(this))
    , mDetailedText(new QTextEdit(this))
    , mButtonBox(new QDialogButtonBox(this))
    , mDetailsButton(nullptr)
{
    auto* mainLayout = new QVBoxLayout(this);
    auto* topLayout = new QHBoxLayout();

    mIconLabel->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    mTextLabel->setWordWrap(true);
    mTextLabel->setTextInteractionFlags(Qt::TextBrowserInteraction);
    mTextLabel->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Minimum);

    topLayout->addWidget(mIconLabel);
    topLayout->addWidget(mTextLabel, 1);

    mainLayout->addLayout(topLayout);
    mainLayout->addWidget(mDetailedText);
    mainLayout->addWidget(mButtonBox);

    // Detailed text is read-only and hidden by default
    mDetailedText->setReadOnly(true);
    mDetailedText->hide();

    // Need both accepted and rejected to properly handle the dialog result when using standard buttons
    connect(mButtonBox, &QDialogButtonBox::accepted, this, &QDialog::accept);
    connect(mButtonBox, &QDialogButtonBox::rejected, this, &QDialog::reject);

    setMinimumSize(400, 200);
    setSizeGripEnabled(true);
}

void CustomQt::ResizableMessageBox::setIcon(QMessageBox::Icon icon)
{
    QStyle* style = this->style();
    int iconSize = style->pixelMetric(QStyle::PM_MessageBoxIconSize, nullptr, this);
    QIcon tmpIcon;

    switch (icon)
    {
        case QMessageBox::Information:
            tmpIcon = style->standardIcon(QStyle::SP_MessageBoxInformation, nullptr, this);
            break;
        case QMessageBox::Warning:
            tmpIcon = style->standardIcon(QStyle::SP_MessageBoxWarning, nullptr, this);
            break;
        case QMessageBox::Critical:
            tmpIcon = style->standardIcon(QStyle::SP_MessageBoxCritical, nullptr, this);
            break;
        case QMessageBox::Question:
            tmpIcon = style->standardIcon(QStyle::SP_MessageBoxQuestion, nullptr, this);
            break;
        default:
            break;
    }

    mIconLabel->setPixmap(tmpIcon.pixmap(iconSize, iconSize));
}

void CustomQt::ResizableMessageBox::setText(const QString& text)
{
    mTextLabel->setText(text);
}

void CustomQt::ResizableMessageBox::setDetailedText(const QString& text)
{
    if (!text.isEmpty())
    {
        mDetailedText->setPlainText(text);

        // Add the "Show Details" button if there is detailed text
        if (!mDetailsButton)
        {
            mDetailsButton = new QPushButton(tr("Show Details..."), this);
            mButtonBox->addButton(mDetailsButton, QDialogButtonBox::ActionRole);
            connect(mDetailsButton, &QPushButton::clicked, this, &ResizableMessageBox::toggleDetails);
        }
    }
}

void CustomQt::ResizableMessageBox::setStandardButtons(QDialogButtonBox::StandardButtons buttons)
{
    mButtonBox->setStandardButtons(buttons);
}

void CustomQt::ResizableMessageBox::toggleDetails()
{
    if (mDetailedText->isVisible())
    {
        mDetailedText->hide();
        mDetailsButton->setText(tr("Show Details..."));
        adjustSize();
    }
    else
    {
        mDetailedText->show();
        mDetailsButton->setText(tr("Hide Details..."));
        // Expand to a larger size when showing details
        resize(qMax(width(), 600), qMax(height(), 400));
    }
}
