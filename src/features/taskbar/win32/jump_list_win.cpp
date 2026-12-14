#include "features/taskbar/jump_list.h"

// windows.h first.
#include <windows.h>
#include <objbase.h>
#include <propkey.h>
#include <propsys.h>
#include <propvarutil.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shobjidl.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <algorithm>
#include <cstring>
#include <iterator>
#include <map>

#include "kernel/win32/com_scope.h"

namespace waku::taskbar {
namespace {

const wchar_t* wide(const QString& text) { return reinterpret_cast<const wchar_t*>(text.utf16()); }

QString recentFolder() {
  PWSTR path = nullptr;
  QString result;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_Recent, 0, nullptr, &path)) && path)
    result = QString::fromWCharArray(path);
  CoTaskMemFree(path);
  return result;
}

// "@file,-id" and "@{package?ms-resource://...}" strings, as the shell shows them.
QString indirect(const QString& text) {
  if (!text.startsWith(QLatin1Char('@'))) return text;
  wchar_t buffer[512] = {};
  if (SUCCEEDED(SHLoadIndirectString(wide(text), buffer, static_cast<UINT>(std::size(buffer)),
                                     nullptr))) {
    return QString::fromWCharArray(buffer);
  }
  return {};
}

QString stringProperty(IPropertyStore* store, const PROPERTYKEY& key) {
  PROPVARIANT value;
  PropVariantInit(&value);
  QString result;
  // Whatever type it was written as (a BSTR, a string vector): as the shell would show it.
  if (SUCCEEDED(store->GetValue(key, &value)) && value.vt != VT_EMPTY) {
    PWSTR text = nullptr;
    if (SUCCEEDED(PropVariantToStringAlloc(value, &text)) && text) {
      result = QString::fromWCharArray(text);
      CoTaskMemFree(text);
    }
  }
  PropVariantClear(&value);
  return result;
}

bool boolProperty(IPropertyStore* store, const PROPERTYKEY& key) {
  PROPVARIANT value;
  PropVariantInit(&value);
  bool result = false;
  if (SUCCEEDED(store->GetValue(key, &value)) && value.vt == VT_BOOL)
    result = value.boolVal != VARIANT_FALSE;
  PropVariantClear(&value);
  return result;
}

// A shell link read from `data` at `offset` (IPersistStream::Load reads just its own bytes), and
// how many bytes it took.
std::optional<std::pair<qsizetype, JumpItem>> loadLink(const QByteArray& data, qsizetype offset) {
  if (offset < 0 || offset >= data.size()) return std::nullopt;
  IStream* stream = SHCreateMemStream(reinterpret_cast<const BYTE*>(data.constData() + offset),
                                      static_cast<UINT>(data.size() - offset));
  if (!stream) return std::nullopt;
  std::optional<std::pair<qsizetype, JumpItem>> result;
  IShellLinkW* link = nullptr;
  if (SUCCEEDED(
          CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link))) &&
      link) {
    IPersistStream* persist = nullptr;
    if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&persist))) && persist) {
      if (SUCCEEDED(persist->Load(stream))) {
        ULARGE_INTEGER position{};
        LARGE_INTEGER zero{};
        stream->Seek(zero, STREAM_SEEK_CUR, &position);
        JumpItem item;
        wchar_t buffer[MAX_PATH * 2] = {};
        if (SUCCEEDED(link->GetPath(buffer, static_cast<int>(std::size(buffer)), nullptr,
                                    SLGP_RAWPATH))) {
          item.path = QString::fromWCharArray(buffer);
        }
        wchar_t arguments[2048] = {};
        if (SUCCEEDED(link->GetArguments(arguments, static_cast<int>(std::size(arguments)))))
          item.arguments = QString::fromWCharArray(arguments);
        buffer[0] = L'\0';
        if (SUCCEEDED(link->GetWorkingDirectory(buffer, static_cast<int>(std::size(buffer)))))
          item.workingDirectory = QString::fromWCharArray(buffer);
        buffer[0] = L'\0';
        int iconIndex = 0;
        if (SUCCEEDED(
                link->GetIconLocation(buffer, static_cast<int>(std::size(buffer)), &iconIndex))) {
          item.iconPath = QString::fromWCharArray(buffer);
          item.iconIndex = iconIndex;
        }
        PIDLIST_ABSOLUTE pidl = nullptr;
        if (SUCCEEDED(link->GetIDList(&pidl)) && pidl) {
          item.idList = QByteArray(reinterpret_cast<const char*>(pidl),
                                   static_cast<qsizetype>(ILGetSize(pidl)));
          if (item.path.isEmpty()) {
            PWSTR name = nullptr;
            if (SUCCEEDED(SHGetNameFromIDList(pidl, SIGDN_NORMALDISPLAY, &name)) && name) {
              item.title = QString::fromWCharArray(name);
              CoTaskMemFree(name);
            }
          }
          CoTaskMemFree(pidl);
        }
        IPropertyStore* store = nullptr;
        if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&store))) && store) {
          item.separator = boolProperty(store, PKEY_AppUserModel_IsDestListSeparator);
          const QString title = indirect(stringProperty(store, PKEY_Title));
          if (!title.isEmpty()) item.title = title;
          store->Release();
        }
        if (item.title.isEmpty()) {
          buffer[0] = L'\0';
          if (SUCCEEDED(link->GetDescription(buffer, static_cast<int>(std::size(buffer)))))
            item.title = indirect(QString::fromWCharArray(buffer));
        }
        if (item.title.isEmpty() && !item.path.isEmpty())
          item.title = QFileInfo(item.path).completeBaseName();
        result = std::make_pair(static_cast<qsizetype>(position.QuadPart), item);
      }
      persist->Release();
    }
    link->Release();
  }
  stream->Release();
  return result;
}

// "knownfolder:{GUID}" (how File Explorer pins Desktop, Downloads, ...) as the folder's path.
QString resolveKnownFolder(const QString& path) {
  static const QString prefix = QStringLiteral("knownfolder:");
  if (!path.startsWith(prefix, Qt::CaseInsensitive)) return path;
  GUID id{};
  if (FAILED(CLSIDFromString(wide(path.mid(prefix.size())), &id))) return path;
  PWSTR folder = nullptr;
  QString result = path;
  if (SUCCEEDED(SHGetKnownFolderPath(id, 0, nullptr, &folder)) && folder)
    result = QString::fromWCharArray(folder);
  CoTaskMemFree(folder);
  return result;
}

// The name File Explorer shows for a path (Desktop, Downloads, a drive's label), else its file
// name.
QString displayName(const QString& path) {
  IShellItem* item = nullptr;
  QString name;
  if (SUCCEEDED(SHCreateItemFromParsingName(wide(path), nullptr, IID_PPV_ARGS(&item))) && item) {
    PWSTR text = nullptr;
    if (SUCCEEDED(item->GetDisplayName(SIGDN_NORMALDISPLAY, &text)) && text) {
      name = QString::fromWCharArray(text);
      CoTaskMemFree(text);
    }
    item->Release();
  }
  if (name.isEmpty()) name = QFileInfo(path).fileName();
  return name.isEmpty() ? path : name;
}

QByteArray readStream(IStorage* storage, const QString& name) {
  QByteArray data;
  IStream* stream = nullptr;
  if (FAILED(
          storage->OpenStream(wide(name), nullptr, STGM_READ | STGM_SHARE_EXCLUSIVE, 0, &stream)) ||
      !stream) {
    return data;
  }
  STATSTG stat{};
  if (SUCCEEDED(stream->Stat(&stat, STATFLAG_NONAME)) && stat.cbSize.QuadPart < (16u << 20)) {
    data.resize(static_cast<qsizetype>(stat.cbSize.QuadPart));
    ULONG read = 0;
    if (FAILED(stream->Read(data.data(), static_cast<ULONG>(data.size()), &read))) data.clear();
    data.resize(static_cast<qsizetype>(read));
  }
  stream->Release();
  return data;
}

// The pinned and the recent documents of an automaticDestinations-ms file. The file is read into
// memory first: File Explorer keeps it open and writes it while the app runs.
void readAutomatic(const QString& path, int maxRecent, std::vector<JumpItem>& pinned,
                   std::vector<JumpItem>& recent) {
  QFile file(path);
  if (!file.open(QIODevice::ReadOnly)) return;
  const QByteArray bytes = file.readAll();
  HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, static_cast<SIZE_T>(bytes.size()));
  if (!memory) return;
  if (void* target = GlobalLock(memory)) {
    std::memcpy(target, bytes.constData(), static_cast<size_t>(bytes.size()));
    GlobalUnlock(memory);
  }
  ILockBytes* lockBytes = nullptr;
  if (FAILED(CreateILockBytesOnHGlobal(memory, TRUE, &lockBytes)) || !lockBytes) {
    GlobalFree(memory);
    return;
  }
  IStorage* storage = nullptr;
  if (SUCCEEDED(StgOpenStorageOnILockBytes(lockBytes, nullptr, STGM_READ | STGM_SHARE_EXCLUSIVE,
                                           nullptr, 0, &storage)) &&
      storage) {
    std::vector<DestEntry> entries = parseDestList(readStream(storage, QStringLiteral("DestList")));
    const auto toItem = [&](const DestEntry& entry) {
      JumpItem item;
      item.document = true;
      item.path = entry.path;
      const QByteArray link = readStream(storage, QString::number(entry.stream, 16));
      if (const auto loaded = loadLink(link, 0)) {
        item.idList = loaded->second.idList;
        if (item.path.isEmpty()) item.path = loaded->second.path;
        item.title = loaded->second.title;
      }
      item.path = resolveKnownFolder(item.path);
      if (!item.path.isEmpty() && !item.path.contains(QLatin1String("://")))
        item.title = displayName(item.path);
      if (item.title.isEmpty()) item.title = item.path;
      return item;
    };
    std::vector<DestEntry> pins;
    std::vector<DestEntry> rest;
    for (const DestEntry& entry : entries) (entry.pinOrder >= 0 ? pins : rest).push_back(entry);
    std::sort(pins.begin(), pins.end(),
              [](const DestEntry& a, const DestEntry& b) { return a.pinOrder < b.pinOrder; });
    std::sort(rest.begin(), rest.end(),
              [](const DestEntry& a, const DestEntry& b) { return a.lastUsed > b.lastUsed; });
    for (const DestEntry& entry : pins) pinned.push_back(toItem(entry));
    for (const DestEntry& entry : rest) {
      if (static_cast<int>(recent.size()) >= maxRecent) break;
      recent.push_back(toItem(entry));
    }
    storage->Release();
  }
  lockBytes->Release();
}

}  // namespace

std::vector<std::pair<QString, QString>> knownFolderIds() {
  std::vector<std::pair<QString, QString>> table;
  for (const KNOWNFOLDERID& id :
       {FOLDERID_Windows, FOLDERID_System, FOLDERID_SystemX86, FOLDERID_ProgramFiles,
        FOLDERID_ProgramFilesX86, FOLDERID_ProgramFilesCommon, FOLDERID_ProgramFilesCommonX86}) {
    PWSTR path = nullptr;
    if (SUCCEEDED(SHGetKnownFolderPath(id, 0, nullptr, &path)) && path) {
      wchar_t guid[64] = {};
      StringFromGUID2(id, guid, static_cast<int>(std::size(guid)));
      table.emplace_back(QString::fromWCharArray(path), QString::fromWCharArray(guid));
    }
    CoTaskMemFree(path);
  }
  return table;
}

JumpList readJumpList(const QStringList& appIds, int maxRecent) {
  JumpList list;
  const kernel::ComScope com(kernel::ComApartment::MultiThreaded);
  const QString recentDir = recentFolder();
  if (recentDir.isEmpty()) return list;
  QString customPath;
  QString automaticPath;
  for (const QString& id : appIds) {
    const QString fileId = jumpListFileId(id);
    const QString custom = recentDir + QStringLiteral("\\CustomDestinations\\") + fileId +
                           QStringLiteral(".customDestinations-ms");
    const QString automatic = recentDir + QStringLiteral("\\AutomaticDestinations\\") + fileId +
                              QStringLiteral(".automaticDestinations-ms");
    if (customPath.isEmpty() && QFileInfo::exists(custom)) customPath = custom;
    if (automaticPath.isEmpty() && QFileInfo::exists(automatic)) automaticPath = automatic;
  }

  std::vector<JumpItem> pinned;
  std::vector<JumpItem> recent;
  if (!automaticPath.isEmpty()) readAutomatic(automaticPath, maxRecent, pinned, recent);
  if (!pinned.empty()) list.sections.push_back({QStringLiteral("Pinned"), pinned});

  std::vector<CustomCategory> categories;
  if (!customPath.isEmpty()) {
    QFile file(customPath);
    if (file.open(QIODevice::ReadOnly))
      categories = parseCustomDestinations(file.readAll(), loadLink);
  }
  bool recentPlaced = false;
  JumpSection tasks{QStringLiteral("Tasks"), {}};
  for (CustomCategory& category : categories) {
    switch (category.kind) {
      case CustomCategory::Kind::Custom:
        list.sections.push_back({category.name, std::move(category.items)});
        break;
      case CustomCategory::Kind::Known:
        if (!recentPlaced && !recent.empty()) {
          list.sections.push_back(
              {category.known == 1 ? QStringLiteral("Frequent") : QStringLiteral("Recent"),
               recent});
          recentPlaced = true;
        }
        break;
      case CustomCategory::Kind::Tasks:
        for (JumpItem& item : category.items) tasks.items.push_back(std::move(item));
        break;
    }
  }
  // Without a custom list the shell shows the recent files (Recent is its default category).
  if (!recentPlaced && !recent.empty() && categories.empty())
    list.sections.push_back({QStringLiteral("Recent"), recent});
  if (!tasks.items.empty()) list.sections.push_back(std::move(tasks));
  return list;
}

void runJumpItem(const JumpItem& item) {
  const kernel::ComScope com(kernel::ComApartment::SingleThreaded);
  if (!item.path.isEmpty()) {
    ShellExecuteW(nullptr, L"open", wide(item.path),
                  item.arguments.isEmpty() ? nullptr : wide(item.arguments),
                  item.workingDirectory.isEmpty() ? nullptr : wide(item.workingDirectory),
                  SW_SHOWNORMAL);
    return;
  }
  if (item.idList.isEmpty()) return;
  SHELLEXECUTEINFOW info{};
  info.cbSize = sizeof(info);
  info.fMask = SEE_MASK_IDLIST | SEE_MASK_INVOKEIDLIST;
  info.lpIDList = const_cast<char*>(item.idList.constData());
  info.lpParameters = item.arguments.isEmpty() ? nullptr : wide(item.arguments);
  info.lpDirectory = item.workingDirectory.isEmpty() ? nullptr : wide(item.workingDirectory);
  info.nShow = SW_SHOWNORMAL;
  ShellExecuteExW(&info);
}

}  // namespace waku::taskbar
