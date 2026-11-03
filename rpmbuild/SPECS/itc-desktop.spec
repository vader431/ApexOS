Name:           itc-desktop
Version:        0.1.0
Release:        1%{?dist}
Summary:        Native React + Tauri v2 Desktop Wrapper for inthecrack.com

License:        MIT
URL:            https://github.com/vader431/ITC-Desktop
Source0:        itc-desktop-%{version}.tar.gz
BuildArch:      noarch

Requires:       bash >= 4.0
Requires:       coreutils
Requires:       xdg-utils

Recommends:     git
Recommends:     curl
Recommends:     (google-chrome-stable or chromium or firefox)

%description
ITC Desktop is a distraction-free desktop application wrapper for browsing
https://inthecrack.com/, built with React 19 and Tauri v2 multi-webview
isolation. Features a custom frameless navigation toolbar, strict domain and
popup guards, persistent session/cookie storage, bookmarks manager, site-scoped
search with autocomplete, privacy blur toggle, boss key panic mode, and an
automated Git/GitHub API self-updater.

%prep
%autosetup

%build
# Pre-built frontend assets and universal launcher; native Tauri binary can be
# compiled on target host via `itc-desktop --build-native`.

%install
rm -rf %{buildroot}

# 1. Main executable launcher (/usr/bin/itc-desktop)
install -D -p -m 0755 bin/itc-desktop %{buildroot}%{_bindir}/itc-desktop

# 2. Internal updater & helper scripts (/usr/libexec/itc-desktop)
install -d %{buildroot}%{_libexecdir}/itc-desktop
install -p -m 0755 libexec/Self-Update.sh %{buildroot}%{_libexecdir}/itc-desktop/Self-Update.sh

# 3. Application source & pre-built frontend bundle (/usr/share/itc-desktop)
install -d %{buildroot}%{_datadir}/itc-desktop
cp -rp app/* %{buildroot}%{_datadir}/itc-desktop/

# 4. Desktop Application Launcher
install -D -p -m 0644 desktop/itc-desktop.desktop %{buildroot}%{_datadir}/applications/itc-desktop.desktop

# 5. Application Icons
install -D -p -m 0644 desktop/itc-desktop.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/itc-desktop.svg
install -D -p -m 0644 desktop/32x32.png %{buildroot}%{_datadir}/icons/hicolor/32x32/apps/itc-desktop.png
install -D -p -m 0644 desktop/128x128.png %{buildroot}%{_datadir}/icons/hicolor/128x128/apps/itc-desktop.png
install -D -p -m 0644 desktop/256x256.png %{buildroot}%{_datadir}/icons/hicolor/256x256/apps/itc-desktop.png

%files
%{_bindir}/itc-desktop
%{_libexecdir}/itc-desktop
%{_datadir}/itc-desktop
%{_datadir}/applications/itc-desktop.desktop
%{_datadir}/icons/hicolor/scalable/apps/itc-desktop.svg
%{_datadir}/icons/hicolor/32x32/apps/itc-desktop.png
%{_datadir}/icons/hicolor/128x128/apps/itc-desktop.png
%{_datadir}/icons/hicolor/256x256/apps/itc-desktop.png

%changelog
* Tue Nov 03 2026 Casey Norhman <vader431@gmail.com> - 0.1.0-1
- Initial packaging of ITC Desktop (React + Tauri v2 wrapper) for Apex OS
- Added universal launcher, desktop entry, icons, and Git/API self-updater

