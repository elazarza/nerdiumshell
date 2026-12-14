#include "features/taskbar/jump_list.h"

#include <QtEndian>
#include <cstring>

namespace waku::taskbar {
namespace {

constexpr quint32 kCategoryEnd = 0xBABFFBAB;
// {00021401-0000-0000-C000-000000000046}, the ShellLink CLSID, as stored.
constexpr unsigned char kShellLinkClsid[16] = {0x01, 0x14, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00,
                                               0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46};

bool readU32(const QByteArray& data, qsizetype& pos, quint32& value) {
  if (pos < 0 || pos + 4 > data.size()) return false;
  value = qFromLittleEndian<quint32>(data.constData() + pos);
  pos += 4;
  return true;
}

bool readU16(const QByteArray& data, qsizetype& pos, quint16& value) {
  if (pos < 0 || pos + 2 > data.size()) return false;
  value = qFromLittleEndian<quint16>(data.constData() + pos);
  pos += 2;
  return true;
}

QString utf16(const QByteArray& data, qsizetype pos, int chars) {
  QString text(chars, Qt::Uninitialized);
  for (int i = 0; i < chars; ++i)
    text[i] = QChar(qFromLittleEndian<quint16>(data.constData() + pos + 2 * i));
  return text;
}

// The links of a category: `count` times the ShellLink CLSID and a link.
bool readLinks(const QByteArray& data, qsizetype& pos, quint32 count, const LinkReader& readLink,
               std::vector<JumpItem>& items) {
  if (count > 1000) return false;
  for (quint32 i = 0; i < count; ++i) {
    if (pos + 16 > data.size() || std::memcmp(data.constData() + pos, kShellLinkClsid, 16) != 0)
      return false;
    pos += 16;
    const auto link = readLink(data, pos);
    if (!link || link->first <= 0) return false;
    pos += link->first;
    items.push_back(link->second);
  }
  return true;
}

}  // namespace

QString jumpListFileId(const QString& appId) {
  quint64 crc = ~0ULL;
  const QString upper = appId.toUpper();
  for (const QChar ch : upper) {
    const char16_t unit = ch.unicode();
    for (const unsigned char byte :
         {static_cast<unsigned char>(unit & 0xFF), static_cast<unsigned char>(unit >> 8)}) {
      crc ^= byte;
      for (int bit = 0; bit < 8; ++bit)
        crc = (crc & 1) ? (crc >> 1) ^ 0x92C64265D32139A4ULL : crc >> 1;
    }
  }
  return QStringLiteral("%1").arg(crc, 16, 16, QLatin1Char('0'));
}

QStringList implicitAppIds(const QString& exePath,
                           const std::vector<std::pair<QString, QString>>& knownFolders) {
  QStringList ids;
  if (exePath.isEmpty()) return ids;
  ids << exePath;
  // The longest folder that holds the program.
  qsizetype best = -1;
  QString replaced;
  for (const auto& [folder, guid] : knownFolders) {
    QString prefix = folder;
    if (!prefix.endsWith(QLatin1Char('\\'))) prefix += QLatin1Char('\\');
    if (exePath.startsWith(prefix, Qt::CaseInsensitive) && prefix.size() > best) {
      best = prefix.size();
      replaced = guid + exePath.mid(prefix.size() - 1);
    }
  }
  if (!replaced.isEmpty()) ids << replaced;
  return ids;
}

std::vector<CustomCategory> parseCustomDestinations(const QByteArray& file,
                                                    const LinkReader& readLink) {
  std::vector<CustomCategory> categories;
  qsizetype pos = 0;
  quint32 version = 0;
  quint32 unused = 0;
  if (!readU32(file, pos, version) || version != 2 || !readU32(file, pos, unused) ||
      !readU32(file, pos, unused)) {
    return categories;
  }
  while (pos + 4 <= file.size()) {
    quint32 type = 0;
    if (!readU32(file, pos, type)) break;
    CustomCategory category;
    quint32 count = 0;
    if (type == 0) {
      quint16 chars = 0;
      if (!readU16(file, pos, chars) || pos + 2 * qsizetype(chars) > file.size()) break;
      category.kind = CustomCategory::Kind::Custom;
      category.name = utf16(file, pos, chars);
      pos += 2 * qsizetype(chars);
      if (!readU32(file, pos, count) || !readLinks(file, pos, count, readLink, category.items))
        break;
    } else if (type == 1) {
      quint32 known = 0;
      if (!readU32(file, pos, known)) break;
      category.kind = CustomCategory::Kind::Known;
      category.known = static_cast<int>(known);
    } else if (type == 2) {
      category.kind = CustomCategory::Kind::Tasks;
      if (!readU32(file, pos, count) || !readLinks(file, pos, count, readLink, category.items))
        break;
    } else {
      break;
    }
    quint32 end = 0;
    if (!readU32(file, pos, end) || end != kCategoryEnd) break;
    categories.push_back(std::move(category));
  }
  return categories;
}

std::vector<DestEntry> parseDestList(const QByteArray& stream) {
  std::vector<DestEntry> entries;
  qsizetype pos = 0;
  quint32 version = 0;
  quint32 count = 0;
  if (!readU32(stream, pos, version) || version < 3 || version > 6 ||
      !readU32(stream, pos, count) || count > 10000) {
    return entries;
  }
  pos = 32;
  constexpr qsizetype kFixed = 130;
  for (quint32 i = 0; i < count; ++i) {
    if (pos + kFixed > stream.size()) break;
    const char* entry = stream.constData() + pos;
    DestEntry dest;
    dest.stream = qFromLittleEndian<qint32>(entry + 0x58);
    dest.lastUsed = qFromLittleEndian<qint64>(entry + 0x64);
    dest.pinOrder = qFromLittleEndian<qint32>(entry + 0x6C);
    const quint16 chars = qFromLittleEndian<quint16>(entry + 0x80);
    if (pos + kFixed + 2 * qsizetype(chars) + 4 > stream.size()) break;
    dest.path = utf16(stream, pos + kFixed, chars);
    pos += kFixed + 2 * qsizetype(chars) + 4;
    if (dest.pinOrder < -1) dest.pinOrder = -1;
    entries.push_back(std::move(dest));
  }
  return entries;
}

}  // namespace waku::taskbar
