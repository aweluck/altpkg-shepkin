Name: shepkin-todo
Version: 1.0
Release: alt1
Summary: Task list for the terminal
License: MIT
Group: Office
BuildArch: noarch
Packager: Shepkin V.A. <shepkin@altlinux.org>
Source0: shepkin-todo

%description
Keep a list of tasks, mark completed items and browse the list
from the command line or a dialog interface in the terminal.

%install
install -D -m755 %SOURCE0 %buildroot%_bindir/shepkin-todo

%files
%_bindir/shepkin-todo

%changelog
* Thu Dec 17 2026 Shepkin V.A. <shepkin@altlinux.org> 1.0-alt1
- Initial release with interactive and command-line task management.
