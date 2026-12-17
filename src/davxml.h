#ifndef DAVXML_H
#define DAVXML_H

#include <QByteArray>
#include <QHash>
#include <QList>
#include <QSet>
#include <QString>
#include <QStringList>

// Minimal WebDAV multistatus parser: enough for CalDAV discovery and calendar-query.
struct DavProp {
    QString text;          // concatenated text of the property (calendar-data, etag, displayname...)
    QStringList hrefs;     // every <href> inside the property
    QSet<QString> names;   // local names of every element nested in the property
    QStringList comps;     // name="" attributes of nested <comp> elements
};

struct DavResponse {
    QString href;
    QHash<QString, DavProp> props;   // only props from a 200 propstat, keyed by local name
};

QList<DavResponse> parseMultistatus(const QByteArray &xml, QString *error = nullptr);

#endif
