#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

#include "features/taskbar/pin_support.h"

namespace waku::taskbar {

// The logo a Store app (a packaged app, AUMID "Family!AppId") shows on the Windows taskbar: the
// Square44x44Logo of its application in AppxManifest.xml, in the variant the shell draws on a
// dark taskbar ("altform-unplated": the mark on a clear background, light coloured), at the
// closest target size. Its window's own icon is often the variant for a light title bar, a
// dark mark that disappears on a dark dock.

// The Square44x44Logo of application `appId` in an AppxManifest.xml (a package-relative path such
// as "Assets\AppList.png"); empty when the manifest names none.
QString manifestLogo(const QByteArray& manifest, const QString& appId);

// The best of `files` (file names in the logo's folder) for the logo `base`.`extension` drawn at
// `size` pixels: the variant for a light surface ("altform-lightunplated") when `light`, else for
// a dark one ("altform-unplated"), then the plated logo; the smallest target size not under
// `size`, else the largest. High-contrast variants are left out. Empty when none matches.
QString pickLogoAsset(const QStringList& files, const QString& base, const QString& extension,
                      int size, bool light);

// Win32: the logo of `aumid` at about `size` pixels for a dark surface; null when it is not a
// packaged app or its manifest or assets cannot be read. Blocking (file reads); not on the GUI
// thread.
IconBitmap packageLogo(const QString& aumid, int size);

}  // namespace waku::taskbar
