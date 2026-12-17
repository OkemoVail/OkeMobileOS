#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QCommandLineParser>
#include <QQuickWindow>
#include <QTimer>
#include <QDir>
#include <QDebug>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCoreApplication::setApplicationName("okem-ui");
    QCoreApplication::setApplicationVersion("0.1.0");
    QCommandLineParser parser;
    parser.setApplicationDescription("Native okemOS shell prototype. Not a compositor or secure lockscreen.");
    parser.addHelpOption();
    parser.addVersionOption();
    parser.addOptions({
        {{"s", "scale"}, "Window scale (1 = 360x760; 3 = 1080x2280).", "factor", "1"},
        {"page", "Initial demo page: lock, home, quick, settings, about, notes, clock, terminal.", "page", "lock"},
        {"wallpaper", "Home wallpaper image file (read only, never copied). Default: [wallpaper] path in ~/.config/okemos/shell.conf, else the bundled image.", "path"},
        {"wallpaper-focus", "Horizontal point of the wallpaper kept centred, 0..1 (default 0.5).", "fraction"},
        {"icon-pack", "Personal icon directory containing app-name.png files (read only, never bundled).", "path"},
        {"capture", "Save a PNG after rendering, then exit.", "path"},
        {"quit-after", "Exit after this many milliseconds (bounded smoke run).", "ms"}
    });
    parser.process(app);
    bool ok = false;
    const double scale = parser.value("scale").toDouble(&ok);
    if (!ok || scale < 0.5 || scale > 4) { qCritical() << "Scale must be 0.5..4"; return 2; }
    const QString page = parser.value("page");
    if (!QStringList{"lock", "home", "quick", "settings", "about", "notes", "clock", "terminal", "calendar", "weather"}.contains(page)) {
        qCritical() << "Unknown page:" << page; return 2;
    }
    int quitAfter = 0;
    if (parser.isSet("quit-after")) {
        quitAfter = parser.value("quit-after").toInt(&ok);
        if (!ok || quitAfter < 1) { qCritical() << "quit-after must be a positive integer"; return 2; }
    }
    // User wallpaper: loaded from the user's own file at runtime, never bundled.
    QSettings config(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/okemos/shell.conf",
                     QSettings::IniFormat);
    QString wallpaper = parser.isSet("wallpaper") ? parser.value("wallpaper") : config.value("wallpaper/path").toString();
    const QString focusText = parser.isSet("wallpaper-focus") ? parser.value("wallpaper-focus")
                                                               : config.value("wallpaper/focus", "0.5").toString();
    const double wallpaperFocus = focusText.toDouble(&ok);
    if (!ok || wallpaperFocus < 0 || wallpaperFocus > 1) { qCritical() << "wallpaper-focus must be 0..1"; return 2; }
    QUrl wallpaperUrl;
    if (!wallpaper.isEmpty()) {
        const QFileInfo info(QDir::cleanPath(wallpaper.startsWith("~/") ? QDir::homePath() + wallpaper.mid(1) : wallpaper));
        if (info.isFile() && info.isReadable()) wallpaperUrl = QUrl::fromLocalFile(info.absoluteFilePath());
        else qWarning() << "Wallpaper not readable, using the bundled image:" << wallpaper;
    }
    QQmlApplicationEngine engine;
    QVariantMap iconOverrides;
    if (parser.isSet("icon-pack")) {
        const QDir icons(parser.value("icon-pack"));
        for (const QString &name : QStringList{"settings", "about", "notes", "clock", "terminal", "calendar", "weather"}) {
            const QFileInfo file(icons.filePath(name + ".png"));
            if (file.isFile() && file.isReadable()) iconOverrides.insert(name, QUrl::fromLocalFile(file.absoluteFilePath()));
        }
    }
    engine.setInitialProperties({{"windowScale", scale}, {"startPage", page},
                                 {"wallpaperSource", wallpaperUrl}, {"wallpaperFocus", wallpaperFocus}, {"iconOverrides", iconOverrides}});
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("OkemShell", "Main");
    if (engine.rootObjects().isEmpty()) return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window) return 1;
    if (parser.isSet("capture")) {
        const QString path = parser.value("capture");
        QTimer::singleShot(700, &app, [window, path] {
            const QImage image = window->grabWindow();
            if (image.isNull() || !image.save(path)) {
                qCritical() << "Could not save screenshot:" << path;
                QCoreApplication::exit(1);
            } else {
                qInfo() << "Captured" << image.size() << "to" << path;
                QCoreApplication::quit();
            }
        });
    }
    if (quitAfter > 0) QTimer::singleShot(quitAfter, &app, &QCoreApplication::quit);
    return app.exec();
}
