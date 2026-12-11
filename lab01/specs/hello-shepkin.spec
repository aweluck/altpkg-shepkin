Name: hello-shepkin
Version: 1.0
Release: alt2
Summary: Greeting for laboratory work 1
License: MIT
Group: Other
BuildArch: noarch
Source0: %name-%version.sh

%description
Prints the student surname, group and laboratory number.

%install
install -Dm755 %SOURCE0 %buildroot%_bindir/%name

%files
%_bindir/%name

%changelog
* Fri Dec 11 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt2
- Install the greeting script.

* Fri Dec 11 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial minimal package.
