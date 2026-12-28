Name:       harbour-tasks8020
Summary:    CalDAV tasks for the Commodore Callback 8020
Version:    %{app_version}
Release:    1
License:    MIT
URL:        https://github.com/TECH4NEWBS-STORE/tasks8020
Source0:    %{name}-%{version}.tar.gz
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   kf5-calendarcore
Requires:   libsailfishapp
Requires:   libaccounts-qt5
Requires:   libsignon-qt5

# The binary is cross-compiled beforehand (build-native.sh); here we only package it.
%define _binary_payload w9.gzdio
%define _source_payload w9.gzdio
%define _build_id_links none
%global debug_package %{nil}
%global __strip /bin/true
%global __os_install_post %{nil}
%global __brp_mangle_shebangs %{nil}
%global __requires_exclude ^.*$
%global __provides_exclude ^.*$

%description
Tasks8020 shows and edits the to-do lists (VTODO) on your Nextcloud over CalDAV. Built for the Commodore Callback 8020: D-pad and
keypad driven, 480x640 screen, C64-style look.

%prep
%setup -q

%build

%install
install -D -m 755 harbour-tasks8020 %{buildroot}%{_bindir}/%{name}
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -r qml %{buildroot}%{_datadir}/%{name}/
install -D -m 644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86 108 128 172 256; do
  install -D -m 644 icons/$s.png %{buildroot}%{_datadir}/icons/hicolor/${s}x${s}/apps/%{name}.png
done

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png

%changelog
* Mon Dec 28 2026 Tasks8020 - 0.3.8-1
- "All done" no longer covers the done tasks when the Done section is open
- Sync now row on the main screen; sync again when the app comes back to the front

* Sat Dec 19 2026 Tasks8020 - 0.3.7-1
- Back on the main screen closes the app

* Sat Dec 19 2026 Tasks8020 - 0.3.6-1
- Shorter name on the phone: "Tasks" in the launcher, on the cover and in the app

* Wed Dec 16 2026 Tasks8020 - 0.3.5-1
- Ask for the Privileged permission: without it Sailjail hides the accounts database

* Wed Dec 16 2026 Tasks8020 - 0.3.4-1
- Find CalDAV accounts by service type or name (e.g. nextcloud-caldav)
- When none is found, show what the app can see of Settings -> Accounts; Check again

* Wed Dec 16 2026 Tasks8020 - 0.3.3-1
- First start asks how to connect: Sailfish account (Settings -> Accounts) or Nextcloud login
- Log out (OK twice) on the Account screen, then choose again

* Wed Dec 16 2026 Tasks8020 - 0.3.2-1
- Stay logged in after the app is closed: settings now live in the folder Sailjail lets the app write

* Wed Dec 16 2026 Tasks8020 - 0.3.1-1
- Launcher icon in the Sailfish OS stock style

* Wed Dec 16 2026 Tasks8020 - 0.3.0-1
- D-pad keys handled at window level (work regardless of focus); key tester
- Uses the CalDAV account from Settings -> Accounts; manual login is a fallback
- Standard Sailfish look
* Wed Dec 16 2026 Tasks8020 - 0.2.0-1
- Sync tasks directly with Nextcloud over CalDAV (Sailfish's own CalDAV sync never downloads tasks)
- Offline cache and upload queue
* Wed Dec 16 2026 Tasks8020 - 0.1.0-1
- First test build for the Commodore Callback 8020
