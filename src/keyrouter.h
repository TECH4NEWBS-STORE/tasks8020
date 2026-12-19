#ifndef KEYROUTER_H
#define KEYROUTER_H

#include <QObject>
#include <QStringList>

class QQuickWindow;

// Catches every hardware key at the window, before QML focus is involved, and hands
// it to QML (the current page's handleKey()). Keys meant for a text field being
// edited (letters, digits, cursor Left/Right, Backspace) are left alone.
// Keeps a short log for the in-app key tester.
class KeyRouter : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QStringList log READ log NOTIFY logChanged)
    // On the home screen Back is left to Sailfish, which closes the app with it.
    Q_PROPERTY(bool backToSystem MEMBER m_backToSystem)
public:
    explicit KeyRouter(QQuickWindow *window);
    QStringList log() const { return m_log; }
    Q_INVOKABLE void clearLog() { m_log.clear(); emit logChanged(); }

    bool eventFilter(QObject *obj, QEvent *event) override;

signals:
    void key(int key, bool pressed, bool autoRepeat, bool inText);
    void logChanged();

private:
    QQuickWindow *m_window;
    QStringList m_log;
    bool m_backToSystem = false;
};

#endif
