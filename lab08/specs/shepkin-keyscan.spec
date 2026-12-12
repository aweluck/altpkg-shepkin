Name: shepkin-keyscan
Version: 0.1
Release: alt2
Summary: Terminal key code and name viewer
License: MIT
Group: Development/Other
Source: %name-%version.tar.gz
Packager: Shepkin V.A. <shepkin@altlinux.org>
BuildRequires: gcc make autoconf automake libtool libncursesw-devel
%def_enable functional_keys

%description
A training ncurses program for studying terminal input and configurable builds.

%prep
%setup

%build
%autoreconf
%configure %{subst_enable functional_keys}
%make_build

%install
%makeinstall_std

%check
make check

%files
%_bindir/keyscan

%changelog
* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 0.1-alt2
- Add functional key recognition build switch.

* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 0.1-alt1
- Initial package of keyscan.
