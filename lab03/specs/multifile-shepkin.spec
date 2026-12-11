Name: multifile-shepkin
Version: 1.0
Release: alt1
Summary: Multifile C example with static and shared variants
License: MIT
Group: Development/Other
Source0: %name-%version.tar.gz
BuildRequires: gcc make diffutils

%description
Two builds of the same command-line example demonstrate linking
against a project archive and against a shared project library.

%prep
%setup -q

%build
%make_build CFLAGS="%optflags"

%install
install -Dpm0755 shepkin-static %buildroot%_bindir/shepkin-static
install -Dpm0755 shepkin-shared %buildroot%_bindir/shepkin-shared
install -Dpm0755 libshepkin.so %buildroot%_libdir/libshepkin.so

%check
%make_build test-built

%files
%_bindir/shepkin-static
%_bindir/shepkin-shared
%_libdir/libshepkin.so

%changelog
* Fri Dec 11 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial package.

