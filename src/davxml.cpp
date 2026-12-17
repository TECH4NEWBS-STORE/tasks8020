#include "davxml.h"

#include <QXmlStreamReader>

QList<DavResponse> parseMultistatus(const QByteArray &xml, QString *error)
{
    QList<DavResponse> out;
    QXmlStreamReader r(xml);

    QStringList stack;
    QList<QString> textStack;
    DavResponse cur;
    QHash<QString, DavProp> pending;    // props of the current propstat
    QString propstatStatus;
    int propIdx = -1;                    // stack index of <prop>
    QString curProp;

    while (!r.atEnd()) {
        r.readNext();
        if (r.isStartElement()) {
            const QString name = r.name().toString();
            stack << name;
            textStack << QString();
            const int depth = stack.size() - 1;
            if (name == QLatin1String("response")) {
                cur = DavResponse();
            } else if (name == QLatin1String("propstat")) {
                pending.clear();
                propstatStatus.clear();
            } else if (name == QLatin1String("prop") && propIdx < 0
                       && depth > 0 && stack.at(depth - 1) == QLatin1String("propstat")) {
                propIdx = depth;
            } else if (propIdx >= 0 && depth == propIdx + 1) {
                curProp = name;
                pending.insert(curProp, DavProp());
            } else if (propIdx >= 0 && depth > propIdx + 1) {
                DavProp &p = pending[curProp];
                p.names.insert(name);
                const QStringRef compName = r.attributes().value(QLatin1String("name"));
                if (name == QLatin1String("comp") && !compName.isEmpty())
                    p.comps << compName.toString();
            }
        } else if (r.isCharacters()) {
            if (!textStack.isEmpty())
                textStack.last() += r.text().toString();
            if (propIdx >= 0 && !curProp.isEmpty() && stack.size() - 1 > propIdx)
                pending[curProp].text += r.text().toString();
        } else if (r.isEndElement()) {
            const QString name = stack.isEmpty() ? QString() : stack.last();
            const QString text = textStack.isEmpty() ? QString() : textStack.last();
            const int depth = stack.size() - 1;
            const QString parent = depth > 0 ? stack.at(depth - 1) : QString();
            if (name == QLatin1String("href")) {
                if (parent == QLatin1String("response"))
                    cur.href = text.trimmed();
                else if (propIdx >= 0 && !curProp.isEmpty())
                    pending[curProp].hrefs << text.trimmed();
            } else if (name == QLatin1String("status") && parent == QLatin1String("propstat")) {
                propstatStatus = text;
            } else if (name == QLatin1String("prop") && depth == propIdx) {
                propIdx = -1;
                curProp.clear();
            } else if (propIdx >= 0 && depth == propIdx + 1) {
                curProp.clear();
            } else if (name == QLatin1String("propstat")) {
                if (propstatStatus.contains(QLatin1String(" 200"))) {
                    for (auto it = pending.constBegin(); it != pending.constEnd(); ++it) {
                        DavProp p = it.value();
                        p.text = p.text.trimmed();
                        cur.props.insert(it.key(), p);
                    }
                }
                pending.clear();
            } else if (name == QLatin1String("response")) {
                out << cur;
            }
            stack.removeLast();
            textStack.removeLast();
        }
    }
    if (r.hasError() && error)
        *error = r.errorString();
    return out;
}
