import 'package:PiliPlus/pages/sponsor_block/ai_skip.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showAiSkipDialog(BuildContext context, VoidCallback refresh) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => const _AiSkipDialog(),
  );
  if (saved == true && context.mounted) refresh();
}

class _AiSkipDialog extends StatefulWidget {
  const _AiSkipDialog();

  @override
  State<_AiSkipDialog> createState() => _AiSkipDialogState();
}

class _AiSkipDialogState extends State<_AiSkipDialog> {
  final config = AiSkipConfig.current;
  late final url = TextEditingController(text: config.baseUrl);
  late final model = TextEditingController(text: config.model);
  late final key = TextEditingController(text: config.apiKey);
  late bool enabled = config.enabled;
  late bool automatic = config.automatic;
  late bool selfPromo = config.selfPromo;
  late bool description = config.description;
  late double confidence = config.confidence;

  @override
  void dispose() {
    url.dispose();
    model.dispose();
    key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final values = {
      'enabled': enabled,
      'automatic': automatic,
      'selfPromo': selfPromo,
      'description': description,
      'confidence': confidence,
      'baseUrl': url.text.trim(),
      'apiKey': key.text.trim(),
      'model': model.text.trim(),
    };
    final next = AiSkipConfig(values);
    if (enabled && (next.endpoint == null || next.model.isEmpty)) {
      SmartDialog.showToast('请填写有效的接口地址和模型名称');
      return;
    }
    await AiSkipConfig.save(values);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('AI 跳过广告'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用 AI 识别'),
            value: enabled,
            onChanged: (v) => setState(() => enabled = v),
          ),
          const Text('启用后会将普通视频的标题、时长、章节和字幕发送到下方接口。无字幕时会选取广告相关弹幕。调用可能收费。'),
          TextField(
            controller: url,
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'API Base',
              hintText: 'https://example.com/v1',
            ),
          ),
          if (url.text.trim().toLowerCase().startsWith('http://'))
            Text('HTTP 会明文传输密钥和内容，建议使用 HTTPS。',
                style: TextStyle(color: ColorScheme.of(context).error)),
          TextField(
            controller: key,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'API Key'),
          ),
          const Text('密钥仅保存在本机缓存中，未加密，不随设置导出。'),
          TextField(
            controller: model,
            decoration: const InputDecoration(labelText: '模型名称'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('自动跳过一次'),
            subtitle: const Text('关闭后显示手动跳过按钮'),
            value: automatic,
            onChanged: (v) => setState(() => automatic = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('包含自我推广'),
            value: selfPromo,
            onChanged: (v) => setState(() => selfPromo = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('同时发送视频简介'),
            value: description,
            onChanged: (v) => setState(() => description = v),
          ),
          Text('最低置信度 ${(confidence * 100).round()}%'),
          Slider(
            min: 0.5,
            max: 1,
            divisions: 10,
            value: confidence,
            onChanged: (v) => setState(() => confidence = v),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
      TextButton(onPressed: _save, child: const Text('保存')),
    ],
  );
}
