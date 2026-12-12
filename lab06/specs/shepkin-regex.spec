Name: shepkin-regex
Version: 1.0
Release: alt1
Summary: POSIX regular expression search and replacement utilities
License: MIT
Group: Development/Other
Packager: Shepkin V.A. <shepkin@altlinux.org>
Source0: %name-%version.tar.gz
BuildRequires: gcc glibc-devel make

%description
Search lines with optional capture positions and replace the first match
using POSIX extended regular expressions.

%prep
%setup -q

%build
%make_build -C sources CFLAGS="%optflags -Wall -Wextra"

%check
make -C sources check

%install
make -C sources DESTDIR=%buildroot PREFIX=%_prefix install

%files
%_bindir/shepkin-regex-find
%_bindir/shepkin-regex-replace
%doc LICENSE

%changelog
* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial build for laboratory work 6
