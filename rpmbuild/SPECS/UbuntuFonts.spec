Name:           UbuntuFonts
Version:        1.0
Release:        1%{?dist}
Summary:        Ubuntu Font Family TrueType Fonts

License:        Ubuntu Font Licence 1.0
URL:            https://design.ubuntu.com/font/
BuildArch:      noarch
Source0:        UbuntuFonts-1.0.tar.gz

Requires:       fontpackages-filesystem

%description
The Ubuntu Font Family are a set of matching new libre/open fonts in development
during 2010-2011. The development is being funded by Canonical on behalf the wider
Free Software community and the Ubuntu project.

%prep
%autosetup -n UbuntuFonts-1

%build
# Fonts are pre-rendered TTF binaries; no compilation needed

%install
rm -rf %{buildroot}
install -m 0755 -d %{buildroot}%{_datadir}/fonts/UbuntuFonts
install -p -m 0644 *.ttf %{buildroot}%{_datadir}/fonts/UbuntuFonts/

%post
if [ -x %{_bindir}/fc-cache ]; then
    %{_bindir}/fc-cache -f %{_datadir}/fonts/UbuntuFonts || :
fi

%postun
if [ $1 -eq 0 ] && [ -x %{_bindir}/fc-cache ]; then
    %{_bindir}/fc-cache -f %{_datadir}/fonts/UbuntuFonts || :
fi

%files
%dir %{_datadir}/fonts/UbuntuFonts
%{_datadir}/fonts/UbuntuFonts/*.ttf

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 1.0-1
- Modernized spec, fixed erroneous MySQL backup summary, and added fc-cache triggers
* Sun Jul 21 2019 Radical - 1.0.0
- Initial rpm release
