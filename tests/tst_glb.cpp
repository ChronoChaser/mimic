#include "glbbinary.h"
#include "textureimage.h"

#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QtEndian>
#include <QTemporaryDir>
#include <QVariantList>
#include <QVariantMap>
#include <QtTest>

class GlbTest : public QObject
{
    Q_OBJECT

private slots:
    void compositeTextures()
    {
        QTemporaryDir temp;
        QVERIFY(temp.isValid());
        const auto path = temp.filePath(QStringLiteral("image #1.psd"));
        const auto scene = temp.filePath(QStringLiteral("scene.mimic"));
        const auto ref = TextureImage::resolve(QStringLiteral("image #1.psd"), scene);
        QCOMPARE(QUrl(ref).toLocalFile(), path);
        QCOMPARE(TextureImage::relative(ref, scene), QStringLiteral("image #1.psd"));
        QCOMPARE(TextureImage::relative(ref, temp.filePath("other/scene.mimic")), QStringLiteral("../image #1.psd"));

        auto decode = [&](const QByteArray &bytes) {
            QFile f(path);
            if (!f.open(QIODevice::WriteOnly) || f.write(bytes) != bytes.size()) return QImage();
            f.close();
            return TextureImage::read(ref);
        };
        // Two pixels of grayscale, 16 bits per sample, then three empty sections.
        auto header = QByteArray::fromHex("38425053 0001 000000000000 0001 00000001 00000002 0010 0001");
        header.append(12, char(0));
        const auto raw = QByteArray::fromHex("1234 5678");
        const auto zip = qCompress(raw).mid(4);
        const auto predicted = qCompress(QByteArray::fromHex("1234 4444")).mid(4);
        for (const auto &data : {QByteArray::fromHex("0000")+raw, QByteArray::fromHex("0002")+zip,
                                 QByteArray::fromHex("0003")+predicted}) {
            const auto img = decode(header+data);
            QCOMPARE(img.size(), QSize(2, 1));
            QCOMPARE(img.pixel(0, 0), qRgb(18, 18, 18));
            QCOMPARE(img.pixel(1, 0), qRgb(86, 86, 86));
        }
        QVERIFY(decode(header + QByteArray::fromHex("0001 0002 fcff")).isNull());
        const auto rgb = QByteArray::fromHex("38425053 0001 000000000000 0003 00000001 00000002 0008 0003");
        const auto packed = QByteArray::fromHex("0001 0003 0002 0002 01ff00 ff80 ff01");
        auto image = decode(rgb + QByteArray(12, char(0)) + packed);
        QCOMPARE(image.pixel(0, 0), qRgb(255, 128, 1));
        QCOMPARE(image.pixel(1, 0), qRgb(0, 128, 1));
    }

    void rigidHierarchyAndAnimation()
    {
        QTemporaryDir temp;
        QVERIFY(temp.isValid());
        const QString path = temp.filePath(QStringLiteral("rigid.glb"));
        QVariantMap channel{{"node", 0}, {"path", "rotation"}, {"interpolation", "LINEAR"},
                            {"times", QVariantList{0, 0.5}},
                            {"values", QVariantList{0, 0, 0, 1, 0, 0, 1, 0}}};
        QVariantMap clip{{"name", "Turn"}, {"channels", QVariantList{channel}},
                         {"extras", QVariantMap{{"loop", true}}}};
        QVariantMap child{{"node", QVariantMap{{"name", "Rotor"}, {"translation", QVariantList{2, 0, 0}}}},
                          {"positions", QVariantList{0, 0, 0, 1, 0, 0, 0, 1, 0}},
                          {"indices", QVariantList{0, 1, 2}}, {"parent", 1},
                          {"clips", QVariantList{clip}}};
        QVariantMap group{{"node", QVariantMap{{"name", "Root"}}}, {"group", true}, {"parent", -1}};
        QString error;
        QVERIFY2(GlbBinary::writeFile(path, {child, group}, error), qPrintable(error));
        QFile file(path);
        QVERIFY(file.open(QIODevice::ReadOnly));
        const auto bytes = file.readAll();
        file.close();
        QVERIFY(bytes.size() >= 20);
        const auto jsonSize = qFromLittleEndian<quint32>(bytes.constData() + 12);
        const auto root = QJsonDocument::fromJson(bytes.mid(20, jsonSize)).object();
        QCOMPARE(root["scenes"][0]["nodes"].toArray(), QJsonArray{1});
        QCOMPARE(root["nodes"][1]["children"].toArray(), QJsonArray{0});
        QVERIFY(root["nodes"][1]["mesh"].isUndefined());
        QCOMPARE(root["nodes"][0]["translation"][0].toInt(), 2);
        QCOMPARE(root["nodes"][0]["mesh"].toInt(-1), 0);
        const auto animation = root["animations"][0].toObject();
        QCOMPARE(animation["name"].toString(), QStringLiteral("Turn"));
        QVERIFY(animation["extras"]["loop"].toBool());
        QCOMPARE(animation["channels"][0]["target"]["node"].toInt(-1), 0);
        QCOMPARE(animation["channels"][0]["target"]["path"].toString(), QStringLiteral("rotation"));
        const auto sampler = animation["samplers"][0].toObject();
        const auto input = root["accessors"][sampler["input"].toInt()].toObject();
        const auto output = root["accessors"][sampler["output"].toInt()].toObject();
        QCOMPARE(input["min"].toArray(), QJsonArray{0});
        QCOMPARE(input["max"].toArray(), QJsonArray{0.5});
        QCOMPARE(output["type"].toString(), QStringLiteral("VEC4"));
        QCOMPARE(output["count"].toInt(), 2);
        QVERIFY(root["bufferViews"][input["bufferView"].toInt()]["target"].isUndefined());
        QVERIFY(root["bufferViews"][output["bufferView"].toInt()]["target"].isUndefined());

        channel["times"] = QVariantList{0, 0};
        clip["channels"] = QVariantList{channel};
        child["clips"] = QVariantList{clip};
        QVERIFY(!GlbBinary::writeFile(path, {child, group}, error));
        QVERIFY(file.open(QIODevice::ReadOnly));
        QCOMPARE(file.readAll(), bytes);
    }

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
