#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>
#include <functional>
#include <optional>
#include <utility>
#include <vector>

namespace waku::taskbar {

// An app's jump list, as the Windows taskbar shows it on a right click: the files pinned to it,
// its own categories (Chrome's "Most visited"), the known ones (Recent, Frequent) and its tasks
// ("New window", "New InPrivate window").
//
// Windows keeps them per app in %APPDATA%\Microsoft\Windows\Recent: CustomDestinations\<id>.
// customDestinations-ms (categories and tasks the app wrote with ICustomDestinationList) and
// AutomaticDestinations\<id>.automaticDestinations-ms (a compound file: the DestList stream of
// recent and pinned entries and one stream per entry, each a shell link). <id> is
// jumpListFileId(app id). No API reads them back; the formats are undocumented and stable since
// Windows 7 (forensics tools read them the same way). Whatever does not parse is skipped.

// One entry: a shell link (a task: a program and its arguments) or a document.
struct JumpItem {
  QString title;
  QString path;  // the target (file system path), empty for a shell namespace item
  QString arguments;
  QString workingDirectory;
  QString iconPath;
  int iconIndex = 0;
  QByteArray idList;  // the target as an ITEMIDLIST, when the link has one
  bool separator = false;
  bool document = false;  // a file the app opened (Pinned, Recent, Frequent): opens with the app
};

struct JumpSection {
  QString title;
  std::vector<JumpItem> items;
};

struct JumpList {
  std::vector<JumpSection> sections;
  bool empty() const {
    for (const auto& section : sections) {
      if (!section.items.empty()) return false;
    }
    return true;
  }
};

// The file name (16 hex digits) Windows gives the jump list of an app id: CRC-64 (reflected,
// polynomial 0x92C64265D32139A4, initial value all ones) of the id in upper case, UTF-16LE.
QString jumpListFileId(const QString& appId);

// The ids Windows may file an app without an AppUserModelID under: its program path as it is, and
// with a known folder (Windows, Program Files, ...) replaced by that folder's GUID. `knownFolders`
// maps folder paths to "{GUID}".
QStringList implicitAppIds(const QString& exePath,
                           const std::vector<std::pair<QString, QString>>& knownFolders);

// A category of a customDestinations-ms file, its links still to be read.
struct CustomCategory {
  enum class Kind { Custom, Known, Tasks };
  Kind kind = Kind::Custom;
  QString name;   // Custom
  int known = 0;  // Known: 1 frequent, 2 recent
  std::vector<JumpItem> items;
};

// Reads one serialized shell link at `offset` of `data`: the item and the bytes it took, or
// nothing when it is not one.
using LinkReader =
    std::function<std::optional<std::pair<qsizetype, JumpItem>>(const QByteArray&, qsizetype)>;

// The categories of a customDestinations-ms file: a 12 byte header (version 2), then per category
// its type (0 custom: a name and links, 1 known: Frequent or Recent, 2 tasks: links), its links
// (each the ShellLink CLSID and the link) and the end mark 0xBABFFBAB. Stops at what does not
// parse, keeping what came before.
std::vector<CustomCategory> parseCustomDestinations(const QByteArray& file,
                                                    const LinkReader& readLink);

// One entry of the DestList stream of an automaticDestinations-ms file.
struct DestEntry {
  int stream = 0;     // the name of its link stream, in hex
  int pinOrder = -1;  // -1: not pinned
  qint64 lastUsed = 0;
  QString path;
};

// The entries of a DestList stream (versions 3 to 6: a 32 byte header, then per entry 130 fixed
// bytes, the path and 4 more bytes). Empty when it does not parse.
std::vector<DestEntry> parseDestList(const QByteArray& stream);

// Win32: the jump list of an app (`appIds`: the ids its files may be under, explicit first),
// `maxRecent` documents at most per known category.
JumpList readJumpList(const QStringList& appIds, int maxRecent);
// Win32: the known-folder table for implicitAppIds.
std::vector<std::pair<QString, QString>> knownFolderIds();
// Win32: runs a task (its program with its arguments, or its shell item).
void runJumpItem(const JumpItem& item);

}  // namespace waku::taskbar
