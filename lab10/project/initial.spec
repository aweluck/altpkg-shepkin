Name: sfeed
Version: 2.4
Release: alt1
Summary: RSS and Atom feed parser and formatters
License: ISC
Group: Networking/Other
URL: https://codemadness.org/sfeed.html
Packager: Shepkin V.A. <shepkin@altlinux.org>
Source: %name-%version.tar.gz
BuildRequires: gcc make libncurses-devel

%description
Sfeed converts RSS and Atom feeds from XML into tab-separated records
and includes tools for formatting, importing and updating feeds.

%prep
%setup

%build
%make_build CFLAGS="%optflags"
