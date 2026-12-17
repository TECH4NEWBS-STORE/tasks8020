#include <QGuiApplication>
#include <QQuickView>
#include <QQmlContext>
#include <QScopedPointer>
#include <sailfishapp.h>

#include "taskstore.h"
#include "keyrouter.h"

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    app->setOrganizationName(QStringLiteral("org.tasks8020"));
    app->setApplicationName(QStringLiteral("harbour-tasks8020"));
    app->setApplicationVersion(QStringLiteral(APP_VERSION));

    TaskStore store;
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    KeyRouter *router = new KeyRouter(view.data());
    view->rootContext()->setContextProperty(QStringLiteral("Store"), &store);
    view->rootContext()->setContextProperty(QStringLiteral("KeyRouter"), router);
    view->setSource(SailfishApp::pathToMainQml());
    view->show();
    return app->exec();
}
