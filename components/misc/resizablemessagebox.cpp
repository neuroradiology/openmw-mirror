#include "resizablemessagebox.hpp"

#include <QFrame>
#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QPushButton>
#include <QScreen>
#include <QStyle>
#include <QTextEdit>
#include <QVBoxLayout>

Misc::ResizableMessageBox::ResizableMessageBox(QWidget* parent)
    : QDialog(parent)
    , mIconLabel(new QLabel(this))
    , mTextLabel(new QLabel(this))
    , mDetailedText(new QTextEdit(this))
    , mSeparator(new QFrame(this))
    , mButtonBox(new QDialogButtonBox(this))
    , mDetailsButton(nullptr)
    , mClickedButton(nullptr)
{
    auto* mainLayout = new QVBoxLayout(this);
    auto* topLayout = new QHBoxLayout();

    mIconLabel->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    mIconLabel->hide();
    mTextLabel->setWordWrap(true);
    mTextLabel->setTextInteractionFlags(Qt::TextBrowserInteraction);
    mTextLabel->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Minimum);

    topLayout->addWidget(mIconLabel);
    topLayout->addWidget(mTextLabel, 1);

    mainLayout->addLayout(topLayout, 0);
    mainLayout->addWidget(mSeparator, 0);
    mainLayout->addWidget(mDetailedText, 1);
    mainLayout->addWidget(mButtonBox, 0);

    mSeparator->setFrameShape(QFrame::HLine);
    mSeparator->setFrameShadow(QFrame::Sunken);
    mSeparator->hide();

    // Detailed text is read-only and hidden by default
    mDetailedText->setReadOnly(true);
    mDetailedText->hide();

    // Route all button clicks through onButtonClicked to handle any role, not just accept/reject
    connect(mButtonBox, &QDialogButtonBox::clicked, this, &ResizableMessageBox::onButtonClicked);

    setMinimumWidth(400);
    setSizeGripEnabled(true);
}

void Misc::ResizableMessageBox::setIcon(QMessageBox::Icon icon)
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
            mIconLabel->hide();
            return;
    }

    mIconLabel->setPixmap(tmpIcon.pixmap(iconSize, iconSize));
    mIconLabel->show();
}

void Misc::ResizableMessageBox::setText(const QString& text)
{
    mTextLabel->setText(text);
}

void Misc::ResizableMessageBox::setDetailedText(const QString& text)
{
    if (!text.isEmpty())
    {
        mDetailedText->setPlainText(text);

        // Add the "Show Details" button if there is detailed text
        if (!mDetailsButton)
        {
            mDetailsButton = new QPushButton(tr("Show Details..."), this);
            mButtonBox->addButton(mDetailsButton, QDialogButtonBox::ActionRole);
            connect(mDetailsButton, &QPushButton::clicked, this, &Misc::ResizableMessageBox::toggleDetails);
        }
    }
    else
    {
        mDetailedText->clear();
        mDetailedText->hide();
        mSeparator->hide();
        if (mDetailsButton)
        {
            mButtonBox->removeButton(mDetailsButton);
            mDetailsButton->deleteLater();
            mDetailsButton = nullptr;
        }
    }
}

void Misc::ResizableMessageBox::setStandardButtons(QMessageBox::StandardButtons buttons)
{
    mButtonBox->setStandardButtons(QDialogButtonBox::StandardButtons(static_cast<int>(buttons)));
}

QPushButton* Misc::ResizableMessageBox::addButton(const QString& text, QMessageBox::ButtonRole role)
{
    return mButtonBox->addButton(text, static_cast<QDialogButtonBox::ButtonRole>(role));
}

void Misc::ResizableMessageBox::addButton(QPushButton* button, QMessageBox::ButtonRole role)
{
    mButtonBox->addButton(button, static_cast<QDialogButtonBox::ButtonRole>(role));
}

QAbstractButton* Misc::ResizableMessageBox::clickedButton() const
{
    return mClickedButton;
}

int Misc::ResizableMessageBox::exec()
{
    QDialog::exec();
    return static_cast<int>(mButtonBox->standardButton(mClickedButton));
}

void Misc::ResizableMessageBox::onButtonClicked(QAbstractButton* button)
{
    mClickedButton = button;
    switch (mButtonBox->buttonRole(button))
    {
        case QDialogButtonBox::RejectRole:
        case QDialogButtonBox::NoRole:
        case QDialogButtonBox::DestructiveRole:
            reject();
            break;
        case QDialogButtonBox::ActionRole:
            // Action buttons (e.g. Show/Hide Details) don't close the dialog
            break;
        default:
            accept();
            break;
    }
}

void Misc::ResizableMessageBox::showEvent(QShowEvent* event)
{
    QDialog::showEvent(event);
    setMinimumHeight(layout()->minimumSize().height());
}

void Misc::ResizableMessageBox::toggleDetails()
{
    if (mDetailedText->isVisible())
    {
        mDetailedText->hide();
        mSeparator->hide();
        mDetailsButton->setText(tr("Show Details..."));
    }
    else
    {
        mSeparator->show();
        mDetailedText->show();
        mDetailsButton->setText(tr("Hide Details..."));
        // Set a sane max then free it for resizing
        mDetailedText->setMaximumHeight(screen()->availableGeometry().height() / 3);
    }
    adjustSize();
    mDetailedText->setMaximumHeight(QWIDGETSIZE_MAX);
    setMinimumHeight(layout()->minimumSize().height());
}
