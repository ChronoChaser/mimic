#include "glbbinary.h"

#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QTemporaryDir>
#include <QVariantList>
#include <QVariantMap>
#include <QtTest>

class GlbTest : public QObject
{
    Q_OBJECT

private slots:
    void roundTripGeometryAndUv()
    {
        QTemporaryDir temp;
        QVERIFY(temp.isValid());
        const QString path = temp.filePath(QStringLiteral("roundtrip.glb"));
        QVariantList parts;
        QVariantMap part;
        part.insert(QStringLiteral("name"), QStringLiteral("Quad"));
        part.insert(QStringLiteral("positions"), QVariantList{
                        -1.0, 0.0, 0.0, 1.0, 0.0, 0.0,
                        1.0, 2.0, 0.0, -1.0, 2.0, 0.0});
        part.insert(QStringLiteral("indices"), QVariantList{0, 1, 2, 0, 2, 3});
        part.insert(QStringLiteral("uvs"), QVariantList{
                        0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0});
        QVariantMap material;
        material.insert(QStringLiteral("color"), QStringLiteral("#336699"));
        material.insert(QStringLiteral("roughness"), 0.4);
        material.insert(QStringLiteral("metalness"), 0.1);
        material.insert(QStringLiteral("opacity"), 1.0);
        part.insert(QStringLiteral("material"), material);
        part.insert(QStringLiteral("materialId"), QStringLiteral("mat-test"));
        parts.push_back(part);

        QString error;
        QVERIFY2(GlbBinary::writeFile(path, parts, error), qPrintable(error));
        const QVariantMap result = GlbBinary::readFile(path);
        QVERIFY2(result.value(QStringLiteral("valid")).toBool(),
                 qPrintable(result.value(QStringLiteral("error")).toString()));
        QCOMPARE(result.value(QStringLiteral("version")).toInt(), 2);
        const QVariantList restored = result.value(QStringLiteral("parts")).toList();
        QCOMPARE(restored.size(), 1);
        const QVariantMap rp = restored.first().toMap();
        QCOMPARE(rp.value(QStringLiteral("name")).toString(), QStringLiteral("Quad"));
        const QVariantList positions = rp.value(QStringLiteral("positions")).toList();
        const QVariantList indices = rp.value(QStringLiteral("indices")).toList();
        QCOMPARE(positions.size(), 12);
        QCOMPARE(indices.size(), 6);
        const QVariantList faceUVs = rp.value(QStringLiteral("faceUVs")).toList();
        QCOMPARE(faceUVs.size(), 2);
        const QVariantList firstUV = faceUVs.first().toList();
        QCOMPARE(firstUV.size(), 3);
        const QVariantList firstPair = firstUV.first().toList();
        QCOMPARE(firstPair[0].toDouble(), 0.0);
        QCOMPARE(firstPair[1].toDouble(), 0.0);
        const QVariantMap rm = rp.value(QStringLiteral("material")).toMap();
        QCOMPARE(rm.value(QStringLiteral("color")).toString(), QStringLiteral("#336699"));
        QVERIFY(qAbs(rm.value(QStringLiteral("roughness")).toDouble() - 0.4) < 0.001);
    }

    void embeddedTextureRoundTrip()
    {
        QTemporaryDir temp;
        QVERIFY(temp.isValid());
        QImage image(4, 4, QImage::Format_RGBA8888);
        image.fill(Qt::red);
        const QString texturePath = temp.filePath(QStringLiteral("texture.png"));
        QVERIFY(image.save(texturePath, "PNG"));
        const QString path = temp.filePath(QStringLiteral("textured.glb"));
        QVariantMap material;
        material.insert(QStringLiteral("color"), QStringLiteral("#FFFFFF"));
        material.insert(QStringLiteral("texture"), QUrl::fromLocalFile(texturePath).toString());
        QVariantMap part;
        part.insert(QStringLiteral("name"), QStringLiteral("Textured"));
        part.insert(QStringLiteral("positions"), QVariantList{0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0});
        part.insert(QStringLiteral("indices"), QVariantList{0, 1, 2});
        part.insert(QStringLiteral("uvs"), QVariantList{0.0, 0.0, 1.0, 0.0, 0.0, 1.0});
        part.insert(QStringLiteral("material"), material);
        part.insert(QStringLiteral("materialId"), QStringLiteral("mat-texture"));
        QString error;
        QVERIFY2(GlbBinary::writeFile(path, QVariantList{part}, error), qPrintable(error));
        const QVariantMap result = GlbBinary::readFile(path);
        QVERIFY2(result.value(QStringLiteral("valid")).toBool(),
                 qPrintable(result.value(QStringLiteral("error")).toString()));
        const QVariantMap restored = result.value(QStringLiteral("parts")).toList().first().toMap();
        const QVariantMap rm = restored.value(QStringLiteral("material")).toMap();
        const QString texture = rm.value(QStringLiteral("texture")).toString();
        QVERIFY(!texture.isEmpty());
        QVERIFY(QFileInfo::exists(QUrl(texture).toLocalFile()));
    }
};

QTEST_MAIN(GlbTest)
#include "tst_glb.moc"
