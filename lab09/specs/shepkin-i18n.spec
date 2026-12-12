Name: shepkin-i18n
Version: 0.1
Release: alt1
Summary: Localized file counter training program
License: MIT
Group: Development/Other
Source: %name-%version.tar.gz
Packager: Shepkin V.A. <shepkin@altlinux.org>
BuildRequires: gcc make autoconf automake gettext gettext-tools
%def_enable summary

%description
Training program demonstrating Russian translations and plural forms with GNU gettext.

%prep
%setup

%build
%autoreconf
%configure %{subst_enable summary}
make -C po update-po
%make_build

%install
%makeinstall_std

%check
msgfmt --check --statistics -o /dev/null po/ru.po

%files
%_bindir/shepkin-i18n
%_datadir/locale/*/LC_MESSAGES/shepkin-i18n.mo

%changelog
* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 0.1-alt1
- Initial package with Russian translations and optional summary.
