import 'package:flutter/material.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Settings')), body: ListView(children: const [ListTile(leading: Icon(Icons.palette_outlined), title: Text('Appearance'), subtitle: Text('Theme and display preferences')), ListTile(leading: Icon(Icons.download_outlined), title: Text('Downloads'), subtitle: Text('Download location and queue settings')), ListTile(leading: Icon(Icons.sync_outlined), title: Text('Tracking'), subtitle: Text('External anime and manga tracking services')), ListTile(leading: Icon(Icons.backup_outlined), title: Text('Backup & restore'), subtitle: Text('Export and restore your library and settings')), ListTile(leading: Icon(Icons.info_outline), title: Text('About Aniyomi Legacy'), subtitle: Text('Flutter migration build'))]));
}
