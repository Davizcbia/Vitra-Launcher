// SPDX-License-Identifier: GPL-3.0-only
#include "ThemeStore.h"
#include "PgTranslate.h"
#include <QBuffer>
#include <QCryptographicHash>
#include <QDate>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUuid>
#include <cmath>

namespace {
// A shared theme file carries its wallpaper as base64 (4/3 of the image).
constexpr qint64 MaxDocument = 24 * 1024 * 1024;
constexpr qint64 MaxImage = 16 * 1024 * 1024;
// A picture chosen on this computer may be larger: it is re-encoded and,
// if need be, scaled down to fit MaxImage.
constexpr qint64 MaxLocalSource = 64 * 1024 * 1024;
// About 8K (7680 x 4320 = 33 MP) for embedded wallpapers; local pictures up
// to 100 MP are read and scaled down to this.
constexpr qint64 MaxPixels = 36 * 1000 * 1000;
constexpr qint64 MaxLocalPixels = 100 * 1000 * 1000;
const QMap<QString, QPair<double, double>>& ranges()
{
    static const QMap<QString, QPair<double, double>> value{
        {"frost",{0,1}}, {"refraction",{0,1}}, {"glare",{0,1}}, {"density",{0,1}}, {"strokeWidth",{0,3}},
        {"refractiveIndex",{1,2.5}}, {"bevelWidth",{1,40}}, {"dispersion",{0,0.3}}, {"magnification",{0.5,2}},
        {"blurSpread",{0,1}}, {"saturation",{0,2.5}}, {"brightness",{0,2}}, {"fresnelAmount",{0,3}},
        {"specularAmount",{0,3}}, {"edgeAmount",{0,3}}, {"shadowAmount",{0,3}}, {"lightAngle",{-180,180}},
        {"interactionStrength",{0,3}}, {"interactionRadius",{10,200}}, {"responseTime",{0,500}},
        {"materialVariant",{0,4}}, {"fusionDistance",{1,100}}, {"sidebarFrost",{0,1}}, {"sidebarGlow",{0,1}},
        {"sidebarGlowCoverage",{0.2,0.65}}, {"sidebarGlowWidth",{80,600}}, {"sidebarGlowBlur",{0,1}},
        {"sidebarGlowSaturation",{0,1}}, {"lensLabelRange",{8,32}},
        // Keep in step with GlassTuning.ranges: a missing key rejects saved themes.
        {"staticTopLight",{0,2}}, {"staticBottomLight",{0,2}}, {"staticBottomGlow",{0,3}},
        {"glassLift",{0,3}}, {"strokeOpacity",{0,1}}
    };
    return value;
}
bool colour(const QJsonValue& value)
{
    static const QRegularExpression hex(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    return value.isString() && hex.match(value.toString()).hasMatch();
}
bool writeJson(const QString& path, const QJsonObject& object)
{
    QSaveFile file(path);
    const auto bytes = QJsonDocument(object).toJson();
    return bytes.size() <= MaxDocument && file.open(QIODevice::WriteOnly) &&
        file.write(bytes) == bytes.size() && file.commit();
}
QJsonObject readJson(const QString& path, QString& error)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() > MaxDocument) {
        error = pgTr("Cannot read theme file (maximum 24 MB)."); return {};
    }
    QJsonParseError parse;
    const auto doc = QJsonDocument::fromJson(file.read(MaxDocument + 1), &parse);
    if (parse.error != QJsonParseError::NoError || !doc.isObject()) {
        error = pgTr("Invalid theme JSON."); return {};
    }
    return doc.object();
}
bool hasTransparency(const QImage& image)
{
    if (!image.hasAlphaChannel()) return false;
    const QImage argb = image.convertToFormat(QImage::Format_ARGB32);
    for (int y = 0; y < argb.height(); ++y) {
        const auto* line = reinterpret_cast<const QRgb*>(argb.constScanLine(y));
        for (int x = 0; x < argb.width(); ++x) if (qAlpha(line[x]) < 255) return true;
    }
    return false;
}
// Photos are stored as JPEG (PNG made them several times larger), pictures
// with transparency as PNG. Too large: lower JPEG quality, then scale down.
QString encodeWallpaper(QImage image, QString& error)
{
    const bool transparent = hasTransparency(image);
    if (!transparent) image = image.convertToFormat(QImage::Format_RGB32);
    for (int attempt = 0; attempt < 8; ++attempt) {
        for (const int quality : transparent ? QList<int>{-1} : QList<int>{92, 85, 78}) {
            QByteArray data;
            QBuffer output(&data); output.open(QIODevice::WriteOnly);
            if (!image.save(&output, transparent ? "PNG" : "JPEG", quality)) {
                error = pgTr("Theme wallpaper cannot be decoded."); return {};
            }
            if (data.size() <= MaxImage)
                return (transparent ? QStringLiteral("data:image/png;base64,") : QStringLiteral("data:image/jpeg;base64,"))
                    + QString::fromLatin1(data.toBase64());
        }
        image = image.scaled(image.size() * 0.8, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    error = pgTr("Theme wallpaper is too large (maximum 16 MB)."); return {};
}
// "data:image/…;base64,…" of a size that is allowed.
bool embedded(const QString& source, QString& error)
{
    if (!source.startsWith("data:image/png;base64,") && !source.startsWith("data:image/jpeg;base64,")) {
        error = pgTr("Theme wallpaper must be embedded in the theme file."); return false;
    }
    if (source.size() - source.indexOf(',') - 1 > (MaxImage + 2) / 3 * 4) {
        error = pgTr("Theme wallpaper is too large (maximum 16 MB)."); return false;
    }
    return true;
}
QString embeddedImage(const QString& source, bool allowLocal, QString& error)
{
    QByteArray bytes;
    bool local = false;
    if (source.startsWith("data:")) {
        if (!embedded(source, error)) return {};
        const auto encoded = source.mid(source.indexOf(',') + 1).toLatin1();
        const auto decoded = QByteArray::fromBase64Encoding(encoded, QByteArray::AbortOnBase64DecodingErrors);
        if (!decoded) { error = pgTr("Invalid theme wallpaper."); return {}; }
        bytes = decoded.decoded;
    } else if (allowLocal && QUrl(source).isLocalFile()) {
        QFile file(QUrl(source).toLocalFile());
        if (!file.open(QIODevice::ReadOnly) || file.size() > MaxLocalSource) {
            error = pgTr("Cannot read wallpaper (maximum 64 MB)."); return {};
        }
        bytes = file.read(MaxLocalSource + 1);
        local = true;
    } else { error = pgTr("Theme wallpaper must be embedded in the theme file."); return {}; }
    QBuffer input(&bytes); input.open(QIODevice::ReadOnly);
    QImageReader reader(&input);
    reader.setAutoTransform(true);
    const QSize size = reader.size();
    const auto format = reader.format().toLower();
    const qint64 pixels = size.isValid() ? qint64(size.width()) * size.height() : 0;
    if (bytes.isEmpty() || (!local && (format != "png" && format != "jpeg" && format != "jpg")) ||
        !size.isValid() || pixels > (local ? MaxLocalPixels : MaxPixels)) {
        error = pgTr("Invalid theme wallpaper or image dimensions."); return {};
    }
    // Large local pictures are decoded straight to about 8K.
    if (pixels > MaxPixels) {
        const double factor = std::sqrt(double(MaxPixels) / double(pixels));
        reader.setScaledSize(QSize(int(size.width() * factor), int(size.height() * factor)));
    }
    const QImage image = reader.read();
    if (image.isNull()) { error = pgTr("Theme wallpaper cannot be decoded."); return {}; }
    // An embedded wallpaper that already fits is kept byte for byte.
    if (!local && bytes.size() <= MaxImage)
        return (format == "png" ? QStringLiteral("data:image/png;base64,") : QStringLiteral("data:image/jpeg;base64,"))
            + QString::fromLatin1(bytes.toBase64());
    return encodeWallpaper(image, error);
}
QJsonObject preset(const QString& name, const QString& mode, const QString& first,
                   const QString& second, const QString& accent, double frost)
{
    return {{"format","vitra-theme"},{"version",1},{"name",name},{"author","Vitra"},
        {"appearance",QJsonObject{{"mode",mode},{"accent",accent},
            {"background",QJsonObject{{"kind","gradient"},{"angle",45},
                {"stops",QJsonArray{QJsonObject{{"color",first},{"position",0}},QJsonObject{{"color",second},{"position",1}}}}}},
            {"glass",QJsonObject{{"frost",frost},{"materialVariant",0}}}}}};
}
QJsonObject prismPreset(const QString& name, const QString& cat = {})
{
    auto result=preset(name,"Dark","#313131","#313131","#96DB59",0.33);
    result.insert("author","Prism Launcher");
    if (!cat.isEmpty()) {
        auto appearance=result.value("appearance").toObject();
        appearance.insert("cat",cat); result.insert("appearance",appearance);
    }
    return result;
}
QVariantMap entry(const QString& id, const QJsonObject& document, bool official)
{
    auto result = document.toVariantMap();
    result.insert("id",id); result.insert("builtIn",official);
    return result;
}
// appearance.background of a theme, and the theme with another picture in it.
QJsonObject backgroundOf(const QJsonObject& document) { return document.value("appearance").toObject().value("background").toObject(); }
QJsonObject withImage(QJsonObject document, const QString& image)
{
    auto appearance = document.value("appearance").toObject();
    auto background = appearance.value("background").toObject();
    background.insert("image", image); appearance.insert("background", background); document.insert("appearance", appearance);
    return document;
}
}

QJsonObject ThemeStore::normalize(const QJsonObject& input, QString& error, bool checkPicture)
{
    auto invalid = [&error](const QString& reason) { error = reason; return QJsonObject{}; };
    if (input.value("format") != "vitra-theme" || input.value("version") != 1)
        return invalid(pgTr("Unsupported theme format or version."));
    const QString name = input.value("name").toString().trimmed(), author = input.value("author").toString().trimmed();
    if (name.isEmpty() || name.size() > 80 || author.size() > 80)
        return invalid(pgTr("Theme name and author must be at most 80 characters."));
    const auto appearance = input.value("appearance").toObject();
    const QString cat=appearance.value("cat").toString();
    if ((!appearance.value("cat").isUndefined() && !appearance.value("cat").isString()) ||
        !QStringList{"","kitteh","rory","rory-flat","teawie"}.contains(cat))
        return invalid(pgTr("Invalid Prism cat."));
    const QString mode = appearance.value("mode").toString();
    if (!QStringList{"Dark","Light","System"}.contains(mode) || !colour(appearance.value("accent")))
        return invalid(pgTr("Invalid theme colour or appearance mode."));
    const auto background = appearance.value("background").toObject();
    const QString kind = background.value("kind").toString();
    if (!QStringList{"gradient","image"}.contains(kind)) return invalid(pgTr("Invalid theme background."));
    QJsonObject cleanBackground{{"kind",kind}};
    if (kind == "image") {
        QString image = background.value("image").toString();
        if (checkPicture) image = embeddedImage(image, false, error);
        else embedded(image, error);
        if (!error.isEmpty()) return {};
        const QString placement = background.value("placement").toString("Fill");
        if (!QStringList{"Fill","Fit","Stretch","Tile","Center"}.contains(placement))
            return invalid(pgTr("Invalid wallpaper placement."));
        cleanBackground.insert("image",image); cleanBackground.insert("placement",placement);
    } else {
        const auto stops = background.value("stops").toArray();
        const auto angle = background.value("angle");
        if (stops.size() < 2 || stops.size() > 8 || !angle.isDouble() || angle.toDouble() < 0 || angle.toDouble() > 360)
            return invalid(pgTr("A theme gradient needs 2 to 8 stops and an angle from 0 to 360."));
        QJsonArray cleaned;
        double previous = -1;
        for (const auto& stop : stops) {
            const auto item = stop.toObject(); const auto position = item.value("position");
            if (!colour(item.value("color")) || !position.isDouble() || position.toDouble() < previous ||
                position.toDouble() < 0 || position.toDouble() > 1) return invalid(pgTr("Invalid theme gradient stop."));
            previous = position.toDouble();
            cleaned.append(QJsonObject{{"color",item.value("color")},{"position",position}});
        }
        cleanBackground.insert("stops",cleaned); cleanBackground.insert("angle",angle);
    }
    if (!appearance.value("glass").isObject()) return invalid(pgTr("Invalid theme glass parameters."));
    QJsonObject glass;
    const auto rawGlass = appearance.value("glass").toObject();
    for (auto it = rawGlass.begin(); it != rawGlass.end(); ++it) {
        if (ranges().contains(it.key())) {
            const auto bounds = ranges().value(it.key());
            if (!it.value().isDouble() || !std::isfinite(it.value().toDouble()) || it.value().toDouble() < bounds.first ||
                it.value().toDouble() > bounds.second || (it.key() == "materialVariant" && std::floor(it.value().toDouble()) != it.value().toDouble()))
                return invalid(pgTr("Invalid theme glass parameter: ") + it.key());
            glass.insert(it.key(),it.value());
        } else if (QStringList{"glassEnabled","fusionEnabled","frostedMode","staticReflection"}.contains(it.key())) {
            if (!it.value().isBool()) return invalid(pgTr("Invalid theme glass parameter: ") + it.key());
            glass.insert(it.key(),it.value());
        } else if (!QStringList{"version","reducedMotion","reducedTransparency","increaseContrast","reduceBrightEffects"}.contains(it.key()))
            return invalid(pgTr("Unknown theme glass parameter: ") + it.key());
        // Accessibility preferences belong to the recipient, never the theme.
    }
    QJsonObject cleanAppearance{{"mode",mode},{"accent",appearance.value("accent")},
        {"background",cleanBackground},{"glass",glass}};
    if (!cat.isEmpty()) cleanAppearance.insert("cat",cat);
    return {{"format","vitra-theme"},{"version",1},{"name",name},{"author",author},
        {"appearance",cleanAppearance}};
}

ThemeStore::ThemeStore(const QString& dataRoot, QObject* parent)
    : QObject(parent), m_directory(QDir(dataRoot).filePath("themes"))
{
    m_official.insert("official-aurora",preset("Aurora","Dark","#122C38","#675291","#65D9D1",0.33));
    m_official.insert("official-dusk",preset("Dusk","Dark","#221C35","#70425A","#C1A3FF",0.42));
    m_official.insert("official-forest",preset("Forest","Dark","#102922","#315C4B","#80D8A3",0.5));
    m_official.insert("official-paper",preset("Paper","Light","#F5F2EB","#DFE8ED","#3268A8",0.55));
    auto bright=preset("Prism Bright","Light","#FFFFFF","#FFFFFF","#89CF54",0.33);
    bright.insert("author","Prism Launcher");
    m_official.insert("official-prism-bright",bright);
    m_official.insert("official-prism-dark",prismPreset("Prism Dark"));
    m_official.insert("official-prism-kitteh",prismPreset("Prism Kitteh","kitteh"));
    m_official.insert("official-prism-rory",prismPreset("Prism Rory","rory"));
    m_official.insert("official-prism-rory-flat",prismPreset("Prism Rory Flat","rory-flat"));
    m_official.insert("official-prism-teawie",prismPreset("Prism Teawie","teawie"));
    static const QRegularExpression id(QStringLiteral("^[0-9a-f-]{36}\\.json$"));
    for (const auto& info : QDir(m_directory).entryInfoList({"*.json"}, QDir::Files | QDir::NoSymLinks, QDir::Name)) {
        if (!id.match(info.fileName()).hasMatch() || m_custom.size() >= 64) continue;
        m_custom.insert(info.baseName(),{});
    }
}
QString ThemeStore::catImage(const QString& id) const
{
    if (!QStringList{"kitteh","rory","rory-flat","teawie"}.contains(id)) return {};
    // Match Prism's original seasonal cat-pack selection order and date ranges.
    const auto now=QDate::currentDate();
    QString suffix;
    if (std::abs(now.daysTo(QDate(now.year(),12,25))) <= 4) suffix="-xmas";
    else if (std::abs(now.daysTo(QDate(now.year(),10,31))) <= 4) suffix="-spooky";
    else if (std::abs(now.daysTo(QDate(now.year(),11,1))) <= 12) suffix="-bday";
    return "qrc:/backgrounds/" + id + suffix;
}
QString ThemeStore::file(const QString& id) const { return QDir(m_directory).filePath(id+".json"); }
// The theme without its picture, so that a start does not read all of the big file.
QString ThemeStore::lightFile(const QString& id) const { return QDir(m_directory).filePath("wallpapers/"+id+".json"); }
// The picture's own file, named by its content and written when it is not there yet; empty if that fails.
QString ThemeStore::wallpaperFile(const QString& embedded) const
{
    const QByteArray bytes=QByteArray::fromBase64(embedded.mid(embedded.indexOf(',')+1).toLatin1());
    const QString folder=QDir(m_directory).filePath("wallpapers");
    const QString extension=embedded.startsWith("data:image/jpeg")?QStringLiteral(".jpg"):QStringLiteral(".png");
    const QString path=QDir(folder).filePath(QString::fromLatin1(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex())+extension);
    if (bytes.isEmpty()) return {};
    if (QFileInfo(path).size()==bytes.size()) return path;
    QSaveFile file(path);
    if (!QDir().mkpath(folder) || !file.open(QIODevice::WriteOnly) || file.write(bytes)!=bytes.size() || !file.commit()) return {};
    return path;
}
QJsonObject ThemeStore::lighten(const QString& id, const QJsonObject& document) const
{
    if (backgroundOf(document).value("kind")!="image") return document;
    const QString picture=wallpaperFile(backgroundOf(document).value("image").toString());
    if (picture.isEmpty()) return document; // As it is: large, but complete.
    const QFileInfo source(file(id));
    writeJson(lightFile(id),{{"size",source.size()},{"changed",source.lastModified().toMSecsSinceEpoch()},
        {"theme",withImage(document,QFileInfo(picture).fileName())}});
    return withImage(document,QUrl::fromLocalFile(picture).toString());
}
QJsonObject ThemeStore::load(const QString& id) const
{
    QString error;
    const QFileInfo source(file(id));
    if (QFile::exists(lightFile(id))) {
        const auto light=readJson(lightFile(id),error);
        const auto theme=light.value("theme").toObject();
        const QString picture=QDir(m_directory).filePath("wallpapers/"+backgroundOf(theme).value("image").toString());
        if (light.value("size").toInteger()==source.size() && light.value("changed").toInteger()==source.lastModified().toMSecsSinceEpoch() &&
            QFileInfo(picture).isFile()) return withImage(theme,QUrl::fromLocalFile(picture).toString());
        error.clear();
    }
    const auto raw=readJson(source.filePath(),error);
    const auto document=error.isEmpty()?normalize(raw,error,false):QJsonObject{};
    return error.isEmpty()?lighten(id,document):QJsonObject{};
}
QJsonObject ThemeStore::document(const QString& id) const
{
    if (m_official.contains(id)) return m_official.value(id);
    const auto it=m_custom.find(id);
    if (it==m_custom.end()) return {};
    if (it->isEmpty()) *it=load(id);
    if (!it->isEmpty()) return *it;
    m_custom.erase(it); m_error=pgTr("Some saved themes could not be loaded.");
    return {};
}
QVariantList ThemeStore::themes() const
{
    QVariantList result;
    for (auto it=m_official.begin();it!=m_official.end();++it) result.append(entry(it.key(),it.value(),true));
    for (const auto& id : m_custom.keys())
        if (const auto saved=document(id); !saved.isEmpty()) result.append(entry(id,saved,false));
    return result;
}
QVariantMap ThemeStore::theme(const QString& id) const
{
    const auto found=document(id);
    return found.isEmpty()?QVariantMap{}:entry(id,found,m_official.contains(id));
}
void ThemeStore::fail(const QString& error) { m_error=error; emit changed(); }
void ThemeStore::succeed()
{
    if (m_error.isEmpty()) return;
    m_error.clear(); emit changed();
}
QVariantMap ThemeStore::store(const QJsonObject& document)
{
    if (m_custom.size() >= 64) { fail(pgTr("The theme library is full (maximum 64 custom themes).")); return {}; }
    const QString id=QUuid::createUuid().toString(QUuid::WithoutBraces);
    if (!QDir().mkpath(m_directory) || !writeJson(file(id),document)) {
        fail(pgTr("Cannot save theme.")); return {};
    }
    m_custom.insert(id,lighten(id,document)); m_error.clear(); emit changed();
    return entry(id,document,false);
}
QVariantMap ThemeStore::saveTheme(const QVariantMap& document)
{
    auto raw=QJsonObject::fromVariantMap(document);
    QString error;
    if (backgroundOf(raw).value("kind")=="image") {
        raw=withImage(raw,embeddedImage(backgroundOf(raw).value("image").toString(),true,error));
        if (!error.isEmpty()) { fail(error); return {}; }
    }
    const auto clean=normalize(raw,error,false);
    if (!error.isEmpty()) { fail(error); return {}; }
    return store(clean);
}
QVariantMap ThemeStore::importTheme(const QUrl& source)
{
    if (!source.isLocalFile()) { fail(pgTr("Choose a local theme file.")); return {}; }
    QString error;
    const auto raw=readJson(source.toLocalFile(),error);
    const auto clean=error.isEmpty()?normalize(raw,error):QJsonObject{};
    if (!error.isEmpty()) { fail(error); return {}; }
    return store(clean);
}
bool ThemeStore::exportTheme(const QString& id, const QUrl& destination)
{
    // The file, not document(): with the picture in it.
    QString error;
    const auto complete=m_custom.contains(id)?readJson(file(id),error):m_official.value(id);
    if (complete.isEmpty() || !destination.isLocalFile() || !writeJson(destination.toLocalFile(),complete)) {
        fail(pgTr("Cannot export theme.")); return false;
    }
    succeed(); return true;
}
bool ThemeStore::removeTheme(const QString& id)
{
    if (!m_custom.contains(id) || !QFile::remove(file(id))) {
        fail(pgTr("Cannot remove theme.")); return false;
    }
    QFile::remove(lightFile(id)); // The picture stays: it may be the background now.
    m_custom.remove(id); m_error.clear(); emit changed(); return true;
}
QString ThemeStore::wallpaperForTheme(const QString& id)
{
    auto background=backgroundOf(document(id));
    if (background.value("kind")!="image") { fail(pgTr("Invalid theme background.")); return {}; }
    if (!QFileInfo(QUrl(background.value("image").toString()).toLocalFile()).isFile() && m_custom.contains(id)) {
        m_custom.insert(id,{}); // Removed since, or it could not be written: once more from the theme's file.
        background=backgroundOf(document(id));
    }
    const QString image=background.value("image").toString();
    if (!QUrl(image).isLocalFile()) { fail(pgTr("Cannot save theme wallpaper.")); return {}; }
    succeed();
    return image;
}
