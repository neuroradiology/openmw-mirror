#include "resizablemessagebox.hpp"

#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QPushButton>
#include <QStyle>
#include <QTextEdit>
#include <QVBoxLayout>

Misc::ResizableMessageBox::ResizableMessageBox(QWidget* parent)
    : QDialog(parent)
    , mIconLabel(new QLabel(this))
    , mTextLabel(new QLabel(this))
    , mDetailedText(new QTextEdit(this))
    , mButtonBox(new QDialogButtonBox(this))
    , mDetailsButton(nullptr)
    , mClickedButton(nullptr)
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

    // Route all button clicks through onButtonClicked to handle any role, not just accept/reject
    connect(mButtonBox, &QDialogButtonBox::clicked, this, &ResizableMessageBox::onButtonClicked);

    setMinimumSize(400, 200);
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
        if (mDetailsButton)
        {
            mButtonBox->removeButton(mDetailsButton);
            mDetailsButton->deleteLater();
            mDetailsButton = nullptr;
        }
        adjustSize();
    }
}

void Misc::ResizableMessageBox::setStandardButtons(QDialogButtonBox::StandardButtons buttons)
{
    mButtonBox->setStandardButtons(buttons);
}

QPushButton* Misc::ResizableMessageBox::addButton(const QString& text, QDialogButtonBox::ButtonRole role)
{
    return mButtonBox->addButton(text, role);
}

void Misc::ResizableMessageBox::addButton(QPushButton* button, QDialogButtonBox::ButtonRole role)
{
    mButtonBox->addButton(button, role);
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

void Misc::ResizableMessageBox::toggleDetails()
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
