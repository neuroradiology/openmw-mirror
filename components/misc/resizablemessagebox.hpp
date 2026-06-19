#ifndef RESIZABLEMESSAGEBOX_HPP
#define RESIZABLEMESSAGEBOX_HPP

#include <QDialog>
#include <QDialogButtonBox>
#include <QMessageBox>

class QAbstractButton;
class QFrame;
class QLabel;
class QPushButton;
class QTextEdit;
class QString;

namespace Misc
{
    /// \brief A custom message box dialog that supports resizing and showing/hiding detailed text.
    ///
    /// This class is designed to be a more flexible alternative to QMessageBox,
    /// allowing for a resizable dialog and the ability to show or hide detailed text on demand.
    /// Made to be a replacement for QMessageBox when the user may want to resize the dialog or view additional details
    /// without overwhelming the main message. It includes an icon, a main text label, a detailed text area, and
    /// standard or custom buttons.
    class ResizableMessageBox : public QDialog
    {
        Q_OBJECT
    public:
        explicit ResizableMessageBox(QWidget* parent = nullptr);

        /// \brief Set the icon to be displayed in the message box.
        /// Uses switch to convert from QMessageBox::Icon to the appropriate standard icon from the current style.
        void setIcon(QMessageBox::Icon icon);

        /// \brief Set the main text to be displayed in the message box.
        void setText(const QString& text);

        /// \brief Set the detailed text to be displayed in the message box. This text can be shown or hidden by the
        /// user.
        void setDetailedText(const QString& text);

        /// \brief Set the standard buttons to be displayed in the message box.
        void setStandardButtons(QMessageBox::StandardButtons buttons);

        /// \brief Add a custom button with the given role.
        QPushButton* addButton(const QString& text, QMessageBox::ButtonRole role);
        void addButton(QPushButton* button, QMessageBox::ButtonRole role);

        /// \brief Returns the button that was clicked to close the dialog, or nullptr if not yet closed.
        QAbstractButton* clickedButton() const;
        /// \brief Executes the dialog and returns the QMessageBox::StandardButton value of the clicked button,
        /// or QMessageBox::NoButton if the clicked button is not a standard button.
        int exec() override;

    protected:
        void showEvent(QShowEvent* event) override;
    private slots:
        void toggleDetails();
        void onButtonClicked(QAbstractButton* button);

    private:
        QLabel* mIconLabel;
        QLabel* mTextLabel;
        QTextEdit* mDetailedText;
        QFrame* mSeparator;
        QDialogButtonBox* mButtonBox;
        QPushButton* mDetailsButton;
        QAbstractButton* mClickedButton;
    };

} // namespace Misc

#endif // RESIZABLEMESSAGEBOX_HPP
