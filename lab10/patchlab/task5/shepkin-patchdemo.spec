Name: shepkin-patchdemo
Version: 1.0
Release: alt2
Summary: Educational patch demonstration
License: MIT
Group: Development/Other
Packager: Shepkin <shepkin@altlinux.org>
Source: %name-%version.tar.gz
Patch0: change.patch
BuildRequires: gcc make

%description
A small educational program demonstrating source patch integration.

%prep
%setup
%autopatch -p2

%build
%make_build CFLAGS="%optflags"

%install
%makeinstall_std PREFIX=%_prefix

%check
./shepkin-patchdemo

%files
%_bindir/shepkin-patchdemo

%changelog
* Sat Dec 12 2026 Shepkin <shepkin@altlinux.org> 1.0-alt2
- Integrate educational source patch.

* Sat Dec 12 2026 Shepkin <shepkin@altlinux.org> 1.0-alt1
- Initial educational package.
