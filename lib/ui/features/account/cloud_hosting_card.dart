import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_controller.dart';
import '../../core/theme/app_theme.dart';

class CloudHostingCard extends StatelessWidget {
  const CloudHostingCard({
    super.key,
    required this.controller,
    required this.wide,
  });

  final AppController controller;
  final bool wide;

  Future<void> _showCloudServerDialog(BuildContext context) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => _CloudServerDialog(controller: controller),
    );
    if (msg != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final st = controller.settings;
    final hosted = st.cloudHosted;
    final hasServer = st.cloudServerUrl.trim().isNotEmpty;
    final hasKey = st.cloudApiKey.trim().isNotEmpty;
    final hasIyuu = st.cloudIyuuToken.trim().isNotEmpty;

    return SoftCard(
      radius: 20,
      padding: EdgeInsets.all(wide ? 22 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_done_outlined, size: 19, color: c.gold),
                    const SizedBox(width: 8),
                    Text(
                      '云端定时托管',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: hosted ? '已同步托管' : '未启动托管',
                      color: hosted ? c.success : c.textMuted,
                      backgroundColor: hosted
                          ? c.successSoft
                          : c.surfaceElevated,
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () => _showCloudServerDialog(context),
                  icon: const Icon(Icons.dns_outlined, size: 16),
                  label: const Text('设置服务器'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '每日 12:00 (UTC+8) 云端自动执行服务器下发的最新活动规则；填入 IYUU Token 可接收微信战报（支持多账号，留空则不推送）。',
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                Text(
                  '服务器：${hasServer ? st.cloudServerUrl : '未设置'}',
                  style: TextStyle(fontSize: 13, color: c.textSecondary),
                ),
                Text(
                  'API Key：${hasKey ? '已配置' : '未填写（必填）'}',
                  style: TextStyle(
                    fontSize: 13,
                    color: hasKey ? c.success : c.warn,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '微信推送：${hasIyuu ? '已配置 IYUU Token' : '未填（不推送）'}',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: controller.cloudHostingBusy
                    ? null
                    : () async {
                        if (!hasServer || !hasKey) {
                          await _showCloudServerDialog(context);
                          return;
                        }
                        final res = await controller.startCloudHosting();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.message)),
                        );
                      },
                icon: controller.cloudHostingBusy
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.surface,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded, size: 17),
                label: const Text('同步凭据并启动托管'),
              ),
              FilledButton.tonalIcon(
                onPressed: controller.cloudHostingBusy
                    ? null
                    : () async {
                        if (!hasServer || !hasKey) {
                          await _showCloudServerDialog(context);
                          return;
                        }
                        final res = await controller.triggerCloudRun();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.message)),
                        );
                      },
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: const Text('云端立即执行'),
              ),
              OutlinedButton.icon(
                onPressed: !hasServer
                    ? null
                    : () {
                        var raw = st.cloudServerUrl.trim();
                        if (!raw.endsWith('/')) raw = '$raw/';
                        final uri = Uri.tryParse(raw);
                        if (uri != null) {
                          unawaited(
                            launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('控制台'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.danger,
                  side: BorderSide(color: c.danger.withValues(alpha: 0.35)),
                ),
                onPressed: controller.cloudHostingBusy
                    ? null
                    : () async {
                        final res = await controller.stopCloudHosting();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.message)),
                        );
                      },
                icon: const Icon(Icons.cloud_off_rounded, size: 16),
                label: const Text('取消托管'),
              ),
            ],
          ),
          if (controller.cloudStatusMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                controller.cloudStatusMessage!,
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CloudServerDialog extends StatefulWidget {
  const _CloudServerDialog({required this.controller});

  final AppController controller;

  @override
  State<_CloudServerDialog> createState() => _CloudServerDialogState();
}

class _CloudServerDialogState extends State<_CloudServerDialog> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _iyuuCtrl;
  bool _obscureKey = true;
  bool _obscureIyuu = true;
  bool _busy = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final st = widget.controller.settings;
    _urlCtrl = TextEditingController(text: st.cloudServerUrl);
    _keyCtrl = TextEditingController(text: st.cloudApiKey);
    _iyuuCtrl = TextEditingController(text: st.cloudIyuuToken);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    _iyuuCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool startHosting}) async {
    if (_urlCtrl.text.trim().isEmpty || _keyCtrl.text.trim().isEmpty) {
      setState(() => _errorMsg = '请填写服务器地址和 API Key（必填）');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    final res = startHosting
        ? await widget.controller.startCloudHosting(
            serverUrl: _urlCtrl.text,
            apiKey: _keyCtrl.text,
            iyuuToken: _iyuuCtrl.text,
          )
        : await widget.controller.saveCloudServerConfig(
            serverUrl: _urlCtrl.text,
            apiKey: _keyCtrl.text,
            iyuuToken: _iyuuCtrl.text,
          );
    if (!mounted) return;
    Navigator.of(context).pop(res.message);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('设置服务器'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '设置后将自动从该服务器拉取最新活动规则；填写 IYUU Token 后可接收微信战报（支持多账号合并推送，留空则不推送）。',
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _urlCtrl,
              decoration: const InputDecoration(
                labelText: '服务器地址（必填）',
                hintText: 'https://sun.timeeternal.cn/dnf',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keyCtrl,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'API Key（必填）',
                hintText: '输入托管服务端的 dnf_... 密钥',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _iyuuCtrl,
              obscureText: _obscureIyuu,
              decoration: InputDecoration(
                labelText: 'IYUU Token（可选，留空不推送）',
                hintText: '多账号填同一 Token 自动合并；多个可用逗号分隔',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureIyuu = !_obscureIyuu),
                  icon: Icon(
                    _obscureIyuu
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                ),
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMsg!,
                style: TextStyle(fontSize: 12.5, color: c.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => _submit(startHosting: false),
          child: const Text('仅保存'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _submit(startHosting: true),
          child: Text(_busy ? '处理中...' : '保存并启动托管'),
        ),
      ],
    );
  }
}
