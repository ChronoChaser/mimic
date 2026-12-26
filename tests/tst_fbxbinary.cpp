#include "fbxbinary.h"
#include "fileio.h"

#include <QFileInfo>
#include <QVariantList>
#include <QVariantMap>
#include <QtTest>

class BinaryFbxTest : public QObject
{
    Q_OBJECT

private slots:
    void recentProjects()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, dir.path());
        const auto app = QCoreApplication::applicationName();
        QCoreApplication::setApplicationName(QUuid::createUuid().toString(QUuid::WithoutBraces));
        const auto cleanup = qScopeGuard([app] {
            QSettings(QStringLiteral("Mimic"), QCoreApplication::applicationName()).clear();
            QCoreApplication::setApplicationName(app);
        });
        FileIo io;
        const auto a = dir.filePath(QStringLiteral("a.mimic"));
        const auto b = dir.filePath(QStringLiteral("b.mimic"));
        QVERIFY(QFile(a).open(QIODevice::WriteOnly));
        QVERIFY(QFile(b).open(QIODevice::WriteOnly));
        io.addRecentFile(a);
        io.addRecentFile(b);
        io.addRecentFile(a);
        QCOMPARE(io.recentFiles(), QStringList({a,b}));
        io.setRecentEnabled(false);
        io.addRecentFile(b);
        QVERIFY(io.recentFiles().isEmpty());
        io.setRecentEnabled(true);
        io.setRecentLimit(1);
        QCOMPARE(FileIo().recentFiles(), QStringList{a});
        io.setRecentLimit(10);
        QCOMPARE(io.recentFiles(), QStringList{a});
        QVERIFY(QFile::remove(a));
        QVERIFY(io.recentFiles().isEmpty());
        io.addRecentFile(b);
        io.clearRecentFiles();
        QVERIFY(io.recentFiles().isEmpty());
    }

    void parse32BitVersion6100()
    {
        checkFixture(QStringLiteral("maya_blend_shape_cube_6100_binary.fbx"), 6100);
    }

    void parse64BitVersion7500()
    {
        checkFixture(QStringLiteral("synthetic_unsafe_cube_7500_binary.fbx"), 7500);
    }

    void fileIoBridge()
    {
        const QString path = QStringLiteral(MIMIC_TEST_DATA_DIR
                                            "/synthetic_unsafe_cube_7500_binary.fbx");
        FileIo io;
        const QVariantMap result = io.readBinaryFbx(QUrl::fromLocalFile(path));
        QVERIFY(result.value(QStringLiteral("binary")).toBool());
        QVERIFY(result.value(QStringLiteral("valid")).toBool());
        QCOMPARE(result.value(QStringLiteral("parts")).toList().size(), 1);
        QCOMPARE(io.lastError(), QString());
    }

private:
    void checkFixture(const QString &name, int expectedVersion)
    {
        const QString path = QStringLiteral(MIMIC_TEST_DATA_DIR "/") + name;
        QVERIFY2(QFileInfo::exists(path), qPrintable(path));
        const QVariantMap result = FbxBinary::readFile(path);
        QVERIFY2(result.value(QStringLiteral("binary")).toBool(), qPrintable(path));
        QVERIFY2(result.value(QStringLiteral("valid")).toBool(),
                 qPrintable(result.value(QStringLiteral("error")).toString()));
        QCOMPARE(result.value(QStringLiteral("version")).toInt(), expectedVersion);

        const QVariantList parts = result.value(QStringLiteral("parts")).toList();
        QCOMPARE(parts.size(), 1);
        const QVariantMap part = parts.first().toMap();
        QVERIFY(!part.value(QStringLiteral("name")).toString().isEmpty());
        const QVariantList nodes = result.value(QStringLiteral("nodes")).toList();
        if (!nodes.isEmpty())
            QVERIFY(!nodes.first().toMap().value(QStringLiteral("id")).toString().isEmpty());
        if (expectedVersion >= 7500)
            QVERIFY(!part.value(QStringLiteral("nodeId")).toString().isEmpty());
        const QVariantList positions = part.value(QStringLiteral("positions")).toList();
        const QVariantList indices = part.value(QStringLiteral("indices")).toList();
        QCOMPARE(positions.size(), 24); // eight vertices
        QCOMPARE(indices.size(), 24);   // six quads
        QCOMPARE(part.value(QStringLiteral("faceUVs")).toList().size(), 6);

        int polygons = 0;
        int current = 0;
        for (const QVariant &value : indices) {
            const int index = value.toInt();
            if (index < 0) {
                ++polygons;
                current = 0;
            } else {
                ++current;
            }
        }
        QCOMPARE(polygons, 6);
        QCOMPARE(part.value(QStringLiteral("materialName")).toString(),
                 QStringLiteral("lambert1"));
        const QVariantMap material = part.value(QStringLiteral("material")).toMap();
        QCOMPARE(material.value(QStringLiteral("color")).toString(),
                 QStringLiteral("#808080"));
    }
};

QTEST_MAIN(BinaryFbxTest)
#include "tst_fbxbinary.moc"
