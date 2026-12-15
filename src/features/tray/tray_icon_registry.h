#pragma once

#include <QSet>
#include <QStringList>
#include <QUuid>
#include <cstdint>
#include <optional>
#include <vector>

#include "features/tray/tray_host.h"
#include "features/tray/tray_types.h"

namespace waku::tray {

// The set of tray icons currently announced, without any UI: which notification belongs to which
// icon, which ones are filtered out, and which owners have gone away. A systray widget (Widgets or
// waku) keeps one view object per icon and maps it by id.
//
// Ports of the icon lifecycle in SystrayWidget: findIcon, the filtered-guid and hide_icons checks
// of onIconModified, onIconDeleted and checkIcons.
//
// Identity: an icon with a guid is found by that guid; failing that (and for icons without one) by
// owner window and icon id. Ids are small integers handed out in arrival order and never reused
// within one registry, so a view can hold one without it ever meaning another icon.
//
// Threads: none of its own; use it from the thread that applies the host's notifications (the
// GUI thread).
class TrayIconRegistry {
 public:
  using Id = int;

  enum class Change { Ignored, Added, Updated };
  struct Result {
    Change change = Change::Ignored;
    Id id = -1;  // valid unless Ignored
    // Older copies of this icon that it replaces (removed from the registry): see modified().
    std::vector<Id> superseded;
  };

  // Icons with these guids (Windows' own battery, volume and network icons) and icons of these
  // executables (names compared without regard to case) are never admitted.
  void setFilter(QSet<QUuid> guids, const QStringList& hiddenExeNames);
  bool isFiltered(const TrayIconData& data) const;

  // A NIM_ADD or NIM_MODIFY notification. Filtered icons are ignored; an icon already known has
  // the fields named by the notification's NIF_* flags copied in (updateIconData); a new one gets
  // an id and starts from the same copy of an empty record.
  //
  // A program that adds its icon again under a new icon id, without deleting the old one, leaves
  // copies behind (FortiClient's FortiTray does on every taskbar restart: Windows' own overflow
  // ends up with a hundred of its shields, and only the newest answers a click). An icon with no
  // guid that matches an older one of the same window in callback message, tooltip and picture
  // replaces it: the older ones are removed and listed in `superseded`.
  Result modified(const TrayIconData& incoming);

  // A NIM_DELETE notification: the id of the icon removed, none when it was not known. The filter
  // does not apply (an icon that was never admitted is simply unknown).
  std::optional<Id> deleted(const TrayIconData& incoming);

  // Removes every icon whose owner window no longer exists and returns their ids in arrival order.
  std::vector<Id> sweepStale(TrayWindowApi& api);

  std::optional<Id> find(const std::optional<QUuid>& guid, std::uint64_t hwnd,
                         std::uint32_t uid) const;
  // The accumulated data of an icon; null for an unknown id.
  const TrayIconData* data(Id id) const;
  // Every id, in arrival order.
  std::vector<Id> ids() const;
  size_t size() const { return entries_.size(); }

 private:
  struct Entry {
    Id id = -1;
    TrayIconData data;
  };

  Entry* findEntry(const std::optional<QUuid>& guid, std::uint64_t hwnd, std::uint32_t uid);
  std::vector<Id> removeOlderCopies(Id id);
  const Entry* findEntry(const std::optional<QUuid>& guid, std::uint64_t hwnd,
                         std::uint32_t uid) const;

  QSet<QUuid> filteredGuids_;
  QStringList hiddenExesLower_;
  std::vector<Entry> entries_;
  Id nextId_ = 0;
};

}  // namespace waku::tray
