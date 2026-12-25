#include "fileio.h"
#include "projectreader.h"
#include "mcpserver.h"
#include "meshgeometry.h"
#include "viewportcapture.h"

#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QTranslator>

#include "texturestore.h"
#ifdef WHACK_APP
constexpr auto appName = "Whack";
constexpr auto appVersion = WHACK_VERSION;
constexpr auto entry = "/whack/Main.qml";
constexpr auto portEnv = "WHACK_MCP_PORT";
constexpr auto defaultPort = "6713";
#else
constexpr auto appName = "Mimic";
constexpr auto appVersion = MIMIC_VERSION;
constexpr auto entry = "/Main.qml";
constexpr auto portEnv = "MIMIC_MCP_PORT";
constexpr auto defaultPort = "6712";
#endif

int main(int argc, char *argv[])
{
    // Mimic draws its entire chrome with QML and Qt Quick Controls Basic.
    // On Unix, avoid initialising a desktop platform theme (KDE's theme in
    // particular reads KConfig and can block or demand write access to the
    // home folder in restricted environments). On Windows, forcing the Unix
    // "generic" theme leaves the qwindows platform plugin without its native
    // theme and crashes during startup instead. Users may still choose a
    // theme explicitly by setting QT_QPA_PLATFORMTHEME themselves.
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORMTHEME")) {
#ifdef Q_OS_WIN
        qputenv("QT_QPA_PLATFORMTHEME", "windows");
#else
        qputenv("QT_QPA_PLATFORMTHEME", "generic");
#endif
    }

    QGuiApplication application(argc, argv);
    application.setApplicationName(QString::fromLatin1(appName));
    application.setApplicationDisplayName(application.applicationName());
    application.setOrganizationName(QStringLiteral("Mimic"));
    application.setOrganizationDomain(QStringLiteral("mimic.local"));
    application.setApplicationVersion(QString::fromLatin1(appVersion));
#ifdef WHACK_APP
    application.setWindowIcon(QIcon(QStringLiteral(":/assets/branding/whack/app-icon-256.png")));
#else
    application.setWindowIcon(QIcon(QStringLiteral(":/assets/branding/app-icon-256.png")));
#endif
    QLocale::setDefault(QLocale(QLocale::Chinese, QLocale::China));
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    QCommandLineParser parser;
#ifdef WHACK_APP
    parser.setApplicationDescription(QStringLiteral("Whack — animate Mimic models."));
    parser.addOption(QCommandLineOption(QStringLiteral("example"), QStringLiteral("Open the Mimi & Mimic animation example.")));
    parser.addPositionalArgument("project", "Open a .whack project or import a .mimic scene.", "[project]");
#else
    parser.setApplicationDescription(
        QStringLiteral("Mimic — a small, intuitive 3D modelling application."));
#endif
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption qmlOption(
        QStringList{QStringLiteral("q"), QStringLiteral("qml")},
        QStringLiteral("Load QML from a source directory (development)."),
        QStringLiteral("directory"));
    const QCommandLineOption screenshotOption(
        QStringLiteral("screenshot"),
        QStringLiteral("Render the window to a PNG and quit (visual smoke test)."),
        QStringLiteral("file"));
    const QCommandLineOption screenshotDelayOption(
        QStringLiteral("screenshot-delay"),
        QStringLiteral("Delay before taking the screenshot, in milliseconds."),
        QStringLiteral("ms"), QStringLiteral("2200"));
    const QCommandLineOption mcpPortOption(
        QStringLiteral("mcp-port"),
        QStringLiteral("MCP HTTP port. Use 0 to disable the server. Defaults to $%1 or %2.").arg(portEnv, defaultPort),
        QStringLiteral("port"), qEnvironmentVariable(portEnv, QString::fromLatin1(defaultPort)));
    const QCommandLineOption devOption(
        QStringLiteral("dev"),
        QStringLiteral("Load QML from the build source directory."));
    parser.addOption(qmlOption);
    parser.addOption(screenshotOption);
    parser.addOption(screenshotDelayOption);
    parser.addOption(mcpPortOption);
    parser.addOption(devOption);
    parser.process(application);

    QTranslator translator;
    const QString localeName = qEnvironmentVariable("MIMIC_LANG", QLocale::system().name());
    if (translator.load(QStringLiteral(":/i18n/mimic_%1.qm").arg(localeName))) {
        application.installTranslator(&translator);
    }

    qmlRegisterType<MeshGeometry>("Mimic.Core", 1, 0, "MeshGeometry");
    qmlRegisterType<TextureStore>("Mimic.Core", 1, 0, "TextureStore");
    qmlRegisterType<ProjectReader>("Mimic.Core", 1, 0, "ProjectReader");
    qmlRegisterType<FileIo>("Mimic.Core", 1, 0, "FileIo");
    qmlRegisterType<McpServer>("Mimic.Core", 1, 0, "McpServer");
    qmlRegisterType<ViewportCapture>("Mimic.Core", 1, 0, "ViewportCapture");

    QUrl qmlUrl(QStringLiteral("qrc:/qml") + QString::fromLatin1(entry));
    bool usingSource = false;
    QString sourceDir = qEnvironmentVariable("MIMIC_QML_DIR");
    if (parser.isSet(qmlOption))
        sourceDir = parser.value(qmlOption);
    else if (parser.isSet(devOption))
        sourceDir = QStringLiteral(MIMIC_SOURCE_DIR "/qml");
    if (!sourceDir.isEmpty()) {
        qmlUrl = QUrl::fromLocalFile(sourceDir + QString::fromLatin1(entry));
        usingSource = true;
    }

    QQmlApplicationEngine engine;
#ifdef WHACK_APP
    engine.rootContext()->setContextProperty(QStringLiteral("WHACK_EXAMPLE"), parser.isSet(QStringLiteral("example")));
    engine.rootContext()->setContextProperty(QStringLiteral("WHACK_PATH"), parser.positionalArguments().value(0));
#endif
    const int mcpPort = parser.value(mcpPortOption).toInt();
    engine.rootContext()->setContextProperty(QStringLiteral("MIMIC_VERSION"), application.applicationVersion());
    engine.rootContext()->setContextProperty(QStringLiteral("MIMIC_MCP_PORT"), mcpPort);
    engine.rootContext()->setContextProperty(QStringLiteral("MIMIC_USING_SOURCE"), usingSource);

    QObject::connect(&engine, &QQmlEngine::exit, &application, &QGuiApplication::exit);

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &application,
        []() { QCoreApplication::exit(2); }, Qt::QueuedConnection);

    engine.load(qmlUrl);
    if (engine.rootObjects().isEmpty())
        return 2;

    if (parser.isSet(screenshotOption)) {
        const QString file = parser.value(screenshotOption);
        const int delay = qBound(100, parser.value(screenshotDelayOption).toInt(), 30000);
        auto *capture = new QTimer(&application);
        capture->setSingleShot(true);
        capture->setInterval(delay);
        QObject::connect(capture, &QTimer::timeout, &application, [&engine, file]() {
            auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
            if (!window) {
                qWarning("Screenshot: root object is not a window");
                QCoreApplication::exit(3);
                return;
            }
            const QImage image = window->grabWindow();
            if (image.isNull() || !image.save(file, "PNG")) {
                qWarning("Screenshot: failed to save %s", qUtf8Printable(file));
                QCoreApplication::exit(3);
                return;
            }
            qInfo("Screenshot written to %s (%dx%d)", qUtf8Printable(file),
                  image.width(), image.height());
            QCoreApplication::quit();
        });
        // A command-line project can still be loading when engine.load returns.
        auto *root = engine.rootObjects().constFirst();
        if (root->property("starting").toBool())
            QObject::connect(root, SIGNAL(startingChanged()), capture, SLOT(start()));
        else
            capture->start();
    }

    return application.exec();
}
