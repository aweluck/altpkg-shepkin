Name: shepkin-lab05-proc-example
Version: 1.0
Release: alt1
Summary: Example Hasher mount requirement
License: MIT
Group: Development/Other
Packager: Shepkin V.A. <shepkin@altlinux.org>
BuildArch: noarch
BuildRequires: /proc

%description
Example of a build requirement for the proc mount point.

%prep

%build
test -r /proc/self/status

%install

%files
