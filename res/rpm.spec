Name:       rmdnexon
Version:    1.4.6
Release:    0
Summary:    RMD Nexon Solutions remote desktop
License:    GPL-3.0
URL:        https://rmd.nexonsolutions.be/
Vendor:     Nexon Solutions <info@nexonsolutions.be>
Requires:   gtk3 libxcb libXfixes alsa-lib libva2 pam gstreamer1-plugins-base
Recommends: libayatana-appindicator-gtk3 libxdo

# https://docs.fedoraproject.org/en-US/packaging-guidelines/Scriptlets/

%description
The best open-source remote desktop client software, written in Rust.

%prep
# we have no source, so nothing here

%build
# we have no source, so nothing here

%global __python %{__python3}

%install
mkdir -p %{buildroot}/usr/bin/
mkdir -p %{buildroot}/usr/share/rmdnexon/
mkdir -p %{buildroot}/usr/share/rmdnexon/files/
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps/
mkdir -p %{buildroot}/usr/share/icons/hicolor/scalable/apps/
install -m 755 $HBB/target/release/rmd_nexon %{buildroot}/usr/bin/rmd_nexon
install $HBB/libsciter-gtk.so %{buildroot}/usr/share/rmdnexon/libsciter-gtk.so
install $HBB/res/rustdesk.service %{buildroot}/usr/share/rmdnexon/files/rmd_nexon.service
install $HBB/res/128x128@2x.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/rmdnexon.png
install $HBB/res/scalable.svg %{buildroot}/usr/share/icons/hicolor/scalable/apps/rmdnexon.svg
install $HBB/res/rustdesk.desktop %{buildroot}/usr/share/rmdnexon/files/
install $HBB/res/rustdesk-link.desktop %{buildroot}/usr/share/rmdnexon/files/

%files
/usr/bin/rmd_nexon
/usr/share/rmdnexon/libsciter-gtk.so
/usr/share/rmdnexon/files/rmd_nexon.service
/usr/share/icons/hicolor/256x256/apps/rmdnexon.png
/usr/share/icons/hicolor/scalable/apps/rmdnexon.svg
/usr/share/rmdnexon/files/rustdesk.desktop
/usr/share/rmdnexon/files/rustdesk-link.desktop
/usr/share/rmdnexon/files/__pycache__/*

%changelog
# let's skip this for now

%pre
# can do something for centos7
case "$1" in
  1)
    # for install
  ;;
  2)
    # for upgrade
    systemctl stop rmd_nexon || true
  ;;
esac

%post
cp /usr/share/rmdnexon/files/rmd_nexon.service /etc/systemd/system/rmd_nexon.service
cp /usr/share/rmdnexon/files/rustdesk.desktop /usr/share/applications/rmdnexon.desktop
cp /usr/share/rmdnexon/files/rustdesk-link.desktop /usr/share/applications/rmdnexon-link.desktop
systemctl daemon-reload
systemctl enable rmd_nexon
systemctl start rmd_nexon
update-desktop-database

%preun
case "$1" in
  0)
    # for uninstall
    systemctl stop rmd_nexon || true
    systemctl disable rmd_nexon || true
    rm /etc/systemd/system/rmd_nexon.service || true
  ;;
  1)
    # for upgrade
  ;;
esac

%postun
case "$1" in
  0)
    # for uninstall
    rm /usr/share/applications/rmdnexon.desktop || true
    rm /usr/share/applications/rmdnexon-link.desktop || true
    update-desktop-database
  ;;
  1)
    # for upgrade
  ;;
esac
