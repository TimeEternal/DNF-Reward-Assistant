import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_controller.dart';

class ImportExportDialog extends StatefulWidget {
  const ImportExportDialog({super.key, required this.controller});

  final AppController controller;

  static Future<void> show(
    BuildContext context,
    AppController controller,
  ) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => ImportExportDialog(controller: controller),
    );
    if (msg != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  State<ImportExportDialog> createState() => _ImportExportDialogState();
}

class _ImportExportDialogState extends State<ImportExportDialog> {
  final TextEditingController _jsonCtrl = TextEditingController();

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('导入 / 导出活动配置'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: widget.controller.exportActivitiesJson(),
                  ),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已复制全部活动配置 JSON 到剪贴板')),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('复制当前活动配置 JSON'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _jsonCtrl,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: '粘贴活动 JSON 以导入',
                hintText: '[{"id": "...", "name": "...", "steps": [...]}]',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton(
          onPressed: () async {
            final res = await widget.controller.importActivitiesJson(
              _jsonCtrl.text,
            );
            if (!context.mounted) return;
            Navigator.of(context).pop(res.message);
          },
          child: const Text('导入'),
        ),
      ],
    );
  }
}
