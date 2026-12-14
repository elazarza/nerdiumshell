#include "features/taskbar/package_logo.h"

#include <QXmlStreamReader>
#include <limits>

namespace waku::taskbar {

QString manifestLogo(const QByteArray& manifest, const QString& appId) {
  QXmlStreamReader xml(manifest);
  bool inApp = false;
  int depth = 0;
  int appDepth = -1;
  while (!xml.atEnd()) {
    const auto token = xml.readNext();
    if (token == QXmlStreamReader::StartElement) {
      ++depth;
      if (xml.name() == QLatin1String("Application")) {
        inApp =
            xml.attributes().value(QLatin1String("Id")).compare(appId, Qt::CaseInsensitive) == 0;
        appDepth = depth;
      } else if (inApp && xml.name() == QLatin1String("VisualElements")) {
        const QString logo = xml.attributes().value(QLatin1String("Square44x44Logo")).toString();
        if (!logo.isEmpty()) return logo;
      }
    } else if (token == QXmlStreamReader::EndElement) {
      if (depth == appDepth) {
        inApp = false;
        appDepth = -1;
      }
      --depth;
    }
  }
  return {};
}

QString pickLogoAsset(const QStringList& files, const QString& base, const QString& extension,
                      int size, bool light) {
  const QString prefix = base + QLatin1Char('.');
  const QString suffix = QLatin1Char('.') + extension;
  QString best;
  // Lower is better: the variant first, then the size.
  long long bestScore = std::numeric_limits<long long>::max();
  for (const QString& file : files) {
    if (!file.startsWith(prefix, Qt::CaseInsensitive) ||
        !file.endsWith(suffix, Qt::CaseInsensitive))
      continue;
    const QString middle = file.mid(prefix.size(), file.size() - prefix.size() - suffix.size());
    int target = -1;
    int scale = -1;
    QString altform;
    bool skip = false;
    for (const QString& part : middle.split(QLatin1Char('_'), Qt::SkipEmptyParts)) {
      const int dash = part.indexOf(QLatin1Char('-'));
      const QString name = (dash < 0 ? part : part.left(dash)).toLower();
      const QString value = dash < 0 ? QString() : part.mid(dash + 1).toLower();
      if (name == QLatin1String("targetsize"))
        target = value.toInt();
      else if (name == QLatin1String("scale"))
        scale = value.toInt();
      else if (name == QLatin1String("altform"))
        altform = value;
      else if (name == QLatin1String("contrast"))
        skip = true;
      else if (name == QLatin1String("theme"))
        altform = value == QLatin1String("light") ? QStringLiteral("lightunplated")
                                                  : QStringLiteral("unplated");
    }
    if (skip) continue;
    // A scale-only asset is the 44 px logo at that scale.
    const int pixels = target > 0 ? target : scale > 0 ? 44 * scale / 100 : 44;
    int variant = 0;
    const QString wanted = light ? QStringLiteral("lightunplated") : QStringLiteral("unplated");
    const QString other = light ? QStringLiteral("unplated") : QStringLiteral("lightunplated");
    if (altform == wanted)
      variant = 0;
    else if (altform.isEmpty())
      variant = 1;
    else if (altform == other)
      variant = 2;
    else
      variant = 3;
    // Not under the size: the smaller the better; under it: the larger the better, after all of
    // those that are big enough.
    const long long sizeScore = pixels >= size ? pixels - size : 100000 + (size - pixels);
    const long long score = variant * 1000000LL + sizeScore;
    if (score < bestScore) {
      bestScore = score;
      best = file;
    }
  }
  return best;
}

}  // namespace waku::taskbar
