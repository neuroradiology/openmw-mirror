#ifndef RESIZABLEMESSAGEBOX_HPP
#define RESIZABLEMESSAGEBOX_HPP

#include <QDialog>
#include <QDialogButtonBox>
#include <QLabel>
#include <QMessageBox>
#include <QPushButton>
#include <QTextEdit>

class ResizableMessageBox : public QDialog
{
    Q_OBJECT
public:
    explicit ResizableMessageBox(QWidget* parent = nullptr);

    void setIcon(QMessageBox::Icon icon);

    void setText(const QString& text);

    void setDetailedText(const QString& text);

    void setStandardButtons(QDialogButtonBox::StandardButtons buttons);

private slots:
    void toggleDetails();

private:
    QLabel* mIconLabel;
    QLabel* mTextLabel;
    QTextEdit* mDetailedText;
    QDialogButtonBox* mButtonBox;
    QPushButton* mDetailsButton;
};

#endif // RESIZABLEMESSAGEBOX_HPP
