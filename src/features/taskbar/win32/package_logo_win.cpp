#include "features/taskbar/package_logo.h"

// windows.h first.
#include <windows.h>
#include <appmodel.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <vector>

namespace waku::taskbar {
namespace {

const wchar_t* wide(const QString& text) { return reinterpret_cast<const wchar_t*>(text.utf16()); }

// The install folder of the first package of `family` (GetPackagesByPackageFamily and
// GetPackagePathByFullName, documented in appmodel.h).
QString packageFolder(const QString& family) {
  UINT32 count = 0;
  UINT32 length = 0;
  if (GetPackagesByPackageFamily(wide(family), &count, nullptr, &length, nullptr) !=
          ERROR_INSUFFICIENT_BUFFER ||
      count == 0 || length == 0) {
    return {};
  }
  std::vector<PWSTR> names(count);
  std::vector<wchar_t> buffer(length);
  if (GetPackagesByPackageFamily(wide(family), &count, names.data(), &length, buffer.data()) !=
          ERROR_SUCCESS ||
      count == 0) {
    return {};
  }
  UINT32 pathLength = 0;
  if (GetPackagePathByFullName(names[0], &pathLength, nullptr) != ERROR_INSUFFICIENT_BUFFER ||
      pathLength == 0) {
    return {};
  }
  std::vector<wchar_t> path(pathLength);
  if (GetPackagePathByFullName(names[0], &pathLength, path.data()) != ERROR_SUCCESS) return {};
  return QString::fromWCharArray(path.data());
}

}  // namespace

IconBitmap packageLogo(const QString& aumid, int size) {
  const int bang = aumid.indexOf(QLatin1Char('!'));
  if (bang <= 0) return {};
  const QString folder = packageFolder(aumid.left(bang));
  if (folder.isEmpty()) return {};
  QFile manifestFile(folder + QStringLiteral("\\AppxManifest.xml"));
  if (!manifestFile.open(QIODevice::ReadOnly)) return {};
  const QString logo = manifestLogo(manifestFile.readAll(), aumid.mid(bang + 1));
  if (logo.isEmpty()) return {};

  const QFileInfo logoInfo(
      QDir(folder).filePath(QString(logo).replace(QLatin1Char('\\'), QLatin1Char('/'))));
  const QDir assets = logoInfo.dir();
  const QString base = logoInfo.completeBaseName();
  const QString extension = logoInfo.suffix();
  const QStringList files =
      assets.entryList({base + QStringLiteral(".*.") + extension}, QDir::Files);
  QString picked = pickLogoAsset(files, base, extension, size, /*light=*/false);
  QString path = picked.isEmpty() ? logoInfo.filePath() : assets.filePath(picked);

  QImage image(path);
  if (image.isNull()) return {};
  image = image.convertToFormat(QImage::Format_ARGB32);
  IconBitmap bitmap;
  bitmap.width = image.width();
  bitmap.height = image.height();
  bitmap.bgra = QByteArray(reinterpret_cast<const char*>(image.constBits()),
                           static_cast<qsizetype>(image.sizeInBytes()));
  // Rows of an ARGB32 image are 4 * width bytes, as IconBitmap expects.
  if (image.bytesPerLine() != image.width() * 4) return {};
  return bitmap;
}

}  // namespace waku::taskbar
