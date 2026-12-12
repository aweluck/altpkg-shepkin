Name: shepkin-tracing
Version: 1.0
Release: alt1
Summary: Training file operation and signal tracing program
License: MIT
Group: Development/Other
Source: %name-%version.tar.gz
BuildRequires: gcc make strace
Packager: Shepkin V.A. <shepkin@altlinux.org>

%description
Training program for controlled syscall faults and signal handling.

%prep
%setup

%build
%make_build -C sources

%install
install -Dm755 sources/signals %buildroot%_bindir/shepkin-tracing

%check
make -C sources check

%files
%_bindir/shepkin-tracing

%changelog
* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial build with syscall injection checks.
