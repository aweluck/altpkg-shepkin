Name: sfeed
Version: 2.4
Release: alt1
Summary: RSS and Atom feed parser and formatting tools
License: ISC
Group: Networking/Other
URL: https://codemadness.org/sfeed.html
Packager: Shepkin V.A. <shepkin@altlinux.org>
Source0: %name-%version.tar.gz
Source1: sfeed-tests.tar.gz
Patch0: 0001-use-gcc.patch
Patch1: 0002-install-paths.patch
BuildRequires: gcc make libncurses-devel diffutils
Requires: curl iconv coreutils gawk findutils grep sed

%description
Sfeed converts RSS and Atom feeds from XML into tab-separated records.
It includes formatters, an interactive curses reader, OPML import and
export, and feed-management scripts.

%prep
%setup
%autopatch -p2

%build
%make_build CFLAGS="%optflags"

%install
%makeinstall_std
install -pm644 LICENSE %buildroot/usr/share/doc/%name-%version/LICENSE

%check
tar -xzf %SOURCE1
bash sfeed-tests/check-sfeed.sh ./sfeed

%files
%_bindir/sfeed*
%_man1dir/sfeed*.1*
%_man5dir/sfeed*.5*
%doc /usr/share/doc/%name-%version/

%changelog
* Sat Dec 12 2026 Shepkin V.A. <shepkin@altlinux.org> 2.4-alt1
- Initial package for ALT Linux p11.
- Select GCC explicitly and adapt default installation paths.
