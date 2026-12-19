#include "keyrouter.h"

#include <QKeyEvent>
#include <QQuickItem>
#include <QQuickWindow>

namespace {
QString keyName(int k, const QString &text)
{
    switch (k) {
    case Qt::Key_Up: return QStringLiteral("Up");
    case Qt::Key_Down: return QStringLiteral("Down");
    case Qt::Key_Left: return QStringLiteral("Left");
    case Qt::Key_Right: return QStringLiteral("Right");
    case Qt::Key_Return: return QStringLiteral("Return");
    case Qt::Key_Enter: return QStringLiteral("Enter");
    case Qt::Key_Select: return QStringLiteral("Select");
    case Qt::Key_Space: return QStringLiteral("Space");
    case Qt::Key_Back: return QStringLiteral("Back");
    case Qt::Key_Escape: return QStringLiteral("Escape");
    case Qt::Key_Backspace: return QStringLiteral("Backspace");
    case Qt::Key_Menu: return QStringLiteral("Menu");
    case Qt::Key_Call: return QStringLiteral("Call");
    case Qt::Key_Hangup: return QStringLiteral("Hangup");
    case Qt::Key_Asterisk: return QStringLiteral("*");
    case Qt::Key_NumberSign: return QStringLiteral("#");
    default: break;
    }
    if (k >= Qt::Key_0 && k <= Qt::Key_9)
        return QString::number(k - Qt::Key_0);
    return text.trimmed().isEmpty() ? QStringLiteral("?") : QStringLiteral("'%1'").arg(text);
}

bool isTextEditor(QQuickItem *item)
{
    return item && (item->inherits("QQuickTextInput") || item->inherits("QQuickTextEdit"));
}
}

KeyRouter::KeyRouter(QQuickWindow *window)
    : QObject(window)
    , m_window(window)
{
    window->installEventFilter(this);
}

bool KeyRouter::eventFilter(QObject *obj, QEvent *event)
{
    if (obj != m_window || (event->type() != QEvent::KeyPress && event->type() != QEvent::KeyRelease))
        return QObject::eventFilter(obj, event);

    QKeyEvent *ke = static_cast<QKeyEvent *>(event);
    const int k = ke->key();
    const bool pressed = event->type() == QEvent::KeyPress;
    QQuickItem *focus = m_window->activeFocusItem();
    const bool inText = isTextEditor(focus);

    // While typing, only navigation/confirm/back keys are ours; the rest edit the text.
    const bool systemBack = m_backToSystem && !inText
            && (k == Qt::Key_Back || k == Qt::Key_Escape || k == Qt::Key_Backspace);
    const bool route = !inText
            || k == Qt::Key_Up || k == Qt::Key_Down
            || k == Qt::Key_Return || k == Qt::Key_Enter || k == Qt::Key_Select
            || k == Qt::Key_Back || k == Qt::Key_Escape;

    if (pressed && !ke->isAutoRepeat()) {
        QString line = QStringLiteral("%1  code 0x%2").arg(keyName(k, ke->text())).arg(k, 0, 16);
        if (ke->nativeScanCode())
            line += QStringLiteral("  scan %1").arg(ke->nativeScanCode());
        line += systemBack ? QStringLiteral("  → system") : route ? QStringLiteral("  → app") : QStringLiteral("  → text field");
        line += QStringLiteral("\nfocus: %1").arg(focus ? QString::fromLatin1(focus->metaObject()->className())
                                                       : QStringLiteral("none"));
        m_log.prepend(line);
        while (m_log.size() > 30)
            m_log.removeLast();
        emit logChanged();
    }

    if (!route || systemBack)
        return false;
    emit key(k, pressed, ke->isAutoRepeat(), inText);
    return true;
}
