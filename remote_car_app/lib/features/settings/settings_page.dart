import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/connection_manager.dart';
import 'settings_provider.dart';

/// 连接设置页（IP / 端口），保存后写入 shared_preferences。
///
/// 从主框架右上角齿轮进入。真实模式下保存会立即用新地址重连；
/// 模拟模式下只保存，不发起任何连接。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final SettingsProvider settings = context.read<SettingsProvider>();
    _hostController = TextEditingController(text: settings.host);
    _portController = TextEditingController(text: settings.port.toString());
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  /// 输入框里「将要连」的地址（未保存预览）
  String get _previewUrl {
    final String host = _hostController.text.trim();
    final String port = _portController.text.trim();
    return 'ws://${host.isEmpty ? '<未填写>' : host}:${port.isEmpty ? '?' : port}/ws';
  }

  Future<void> _save() async {
    final String host = _hostController.text.trim();
    final int? port = int.tryParse(_portController.text.trim());

    if (port == null) {
      setState(() => _errorText = '端口需为 1~65535 的数字');
      return;
    }

    final SettingsProvider settings = context.read<SettingsProvider>();
    final ConnectionManager connection = context.read<ConnectionManager>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final bool ok = await settings.save(host: host, port: port);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _errorText = host.isEmpty ? '请填写硬件 IP 或主机名' : '端口需在 1~65535 之间';
      });
      return;
    }

    await connection.updateEndpoint(host: host, port: port);
    if (!mounted) return;

    setState(() => _saving = false);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            connection.isMock
                ? '已保存：${settings.wsUrl}（切到真实模式后生效）'
                : '已保存：正在用新地址重连 ${settings.wsUrl}',
          ),
          duration: const Duration(milliseconds: 1800),
        ),
      );
  }

  Future<void> _restoreDefault() async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    await settings.reset();
    if (!mounted) return;
    setState(() {
      _hostController.text = settings.host;
      _portController.text = settings.port.toString();
      _errorText = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ConnectionManager connection = context.watch<ConnectionManager>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '连接设置',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          // 当前状态提示
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  connection.isMock ? Icons.science_outlined : Icons.wifi_tethering,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    connection.isMock
                        ? '当前为模拟模式，保存地址不会发起连接'
                        : '当前为真实模式，保存后立即重连',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _Field(
            label: 'IP / 主机名',
            controller: _hostController,
            hintText: '例如 192.168.4.1',
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() => _errorText = null),
          ),
          const SizedBox(height: 14),
          _Field(
            label: '端口',
            controller: _portController,
            hintText: '81',
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            onChanged: (_) => setState(() => _errorText = null),
          ),
          const SizedBox(height: 14),

          // 地址预览
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: <Widget>[
                const Text('目标地址', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _previewUrl,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_errorText != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _errorText!,
                style: const TextStyle(color: AppTheme.danger, fontSize: 11),
              ),
            ),

          const SizedBox(height: 20),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: const Color(0xFF06231C),
                disabledBackgroundColor: AppTheme.surfaceHigh,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF06231C)),
                    )
                  : const Text(
                      '保存并应用',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: _saving ? null : _restoreDefault,
              child: const Text(
                '恢复默认地址',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
            ),
          ),

          const SizedBox(height: 8),
          const _Hint(
            text: '1. 地址持久化在手机本地，重启 App 自动带出。\n'
                '2. 手机需先连上车的 WiFi（或与车同一个路由器），再切到真实模式。\n'
                '3. 连不上时先到控制页看状态条：是「连接异常」还是「信号丢失」。',
          ),
          const SizedBox(height: 8),
          Text(
            '当前已保存：${settings.wsUrl}',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// 统一样式的输入框
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.hintText,
    this.keyboardType,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? hintText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          style: const TextStyle(color: AppTheme.textPrimary, fontSize: 15),
          cursorColor: AppTheme.accent,
          decoration: InputDecoration(
            isDense: true,
            hintText: hintText,
            hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            filled: true,
            fillColor: AppTheme.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.accent),
            ),
          ),
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface.withAlpha(150),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        text,
        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.6),
      ),
    );
  }
}
