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
};

#endif
