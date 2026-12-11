Name: show-shepkin
Version: 1.0
Release: alt1
Summary: A simple terminal text pager
License: MIT
Group: Text tools
Source0: %name-%version.tar.gz
BuildRequires: libncurses-devel

%description
Show opens a text file and displays it one page at a time in a terminal.

%prep
%setup -q

%build
%make_build -C %_builddir/%name-%version CFLAGS="%optflags -g"

%install
install -Dpm0755 Show %buildroot%_bindir/Show

%files
%_bindir/Show

%changelog
* Fri Dec 11 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial build for ALT Linux.
