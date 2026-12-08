import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';

class WebSettingsPage extends StatelessWidget {
  const WebSettingsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (DesktopSettingPage.tabKeys.contains(SettingsTabKey.support))
          IconButton(
            icon: const Icon(Icons.support_agent_outlined),
            tooltip: translate('Support'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (BuildContext context) => DesktopSettingPage(
                    initialTabkey: SettingsTabKey.support,
                  ),
                ),
              );
            },
          ),
        IconButton(
          icon: const Icon(Icons.more_vert),
          tooltip: translate('Settings'),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (BuildContext context) =>
                    DesktopSettingPage(initialTabkey: SettingsTabKey.general),
              ),
            );
          },
        ),
      ],
    );
  }
}
