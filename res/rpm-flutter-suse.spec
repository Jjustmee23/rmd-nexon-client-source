Name:       rmdnexon
Version:    1.4.6
Release:    0
Summary:    RMD Nexon Solutions remote desktop (Flutter)
License:    GPL-3.0
URL:        https://rmd.nexonsolutions.be/
Vendor:     Nexon Solutions <info@nexonsolutions.be>
Requires:   gtk3 libxcb1 libXfixes3 alsa-utils libXtst6 libva2 pam gstreamer-plugins-base gstreamer-plugin-pipewire
Recommends: libayatana-appindicator3-1 xdotool
Provides:   libdesktop_drop_plugin.so()(64bit), libdesktop_multi_window_plugin.so()(64bit), libfile_selector_linux_plugin.so()(64bit), libflutter_custom_cursor_plugin.so()(64bit), libflutter_linux_gtk.so()(64bit), libscreen_retriever_plugin.so()(64bit), libtray_manager_plugin.so()(64bit), liburl_launcher_linux_plugin.so()(64bit), libwindow_manager_plugin.so()(64bit), libwindow_size_plugin.so()(64bit), libtexture_rgba_renderer_plugin.so()(64bit)

# https://docs.fedoraproject.org/en-US/packaging-guidelines/Scriptlets/

%description
RMD Nexon Solutions remote desktop client (Flutter UI).

%prep
# we have no source, so nothing here

%build
# we have no source, so nothing here

# %global __python %{__python3}

%install

mkdir -p "%{buildroot}/usr/share/rmdnexon" && cp -r ${HBB}/flutter/build/linux/x64/release/bundle/* -t "%{buildroot}/usr/share/rmdnexon"
mkdir -p "%{buildroot}/usr/bin"
install -Dm 644 $HBB/res/rustdesk.service "%{buildroot}/usr/share/rmdnexon/files/rmd_nexon.service"
install -Dm 644 $HBB/res/rustdesk.desktop -t "%{buildroot}/usr/share/rmdnexon/files"
install -Dm 644 $HBB/res/rustdesk-link.desktop -t "%{buildroot}/usr/share/rmdnexon/files"
install -Dm 644 $HBB/res/128x128@2x.png "%{buildroot}/usr/share/icons/hicolor/256x256/apps/rmdnexon.png"
install -Dm 644 $HBB/res/scalable.svg "%{buildroot}/usr/share/icons/hicolor/scalable/apps/rmdnexon.svg"

%files
/usr/share/rmdnexon/*
/usr/share/rmdnexon/files/rmd_nexon.service
/usr/share/icons/hicolor/256x256/apps/rmdnexon.png
/usr/share/icons/hicolor/scalable/apps/rmdnexon.svg
/usr/share/rmdnexon/files/rustdesk.desktop
/usr/share/rmdnexon/files/rustdesk-link.desktop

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
ln -sf /usr/share/rmdnexon/rmd_nexon /usr/bin/rmd_nexon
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
    rm /usr/bin/rmd_nexon || true
    rmdir /usr/lib/rustdesk || true
    rmdir /usr/local/rustdesk || true
    rmdir /usr/share/rmdnexon || true
    rm /usr/share/applications/rmdnexon.desktop || true
    rm /usr/share/applications/rmdnexon-link.desktop || true
    update-desktop-database
  ;;
  1)
    # for upgrade
    rmdir /usr/lib/rustdesk || true
    rmdir /usr/local/rustdesk || true
  ;;
esac
