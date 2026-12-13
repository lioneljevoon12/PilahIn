import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/server_address.dart';
import '../core/theme.dart';
import '../state/server_address_provider.dart';

/// Contoh yang ditampilkan saat alamat tidak valid.
const String serverAddressExample = 'http://192.168.1.3:8082';

/// Dialog "Alamat server" untuk mencoba APK dengan server di jaringan lokal.
/// Hanya dibuka dari build non-rilis.
Future<void> showServerSettingsDialog(BuildContext context) {
  return showDialog<void>(context: context, builder: (_) => const ServerSettingsDialog());
}

class ServerSettingsDialog extends ConsumerStatefulWidget {
  const ServerSettingsDialog({super.key});

  @override
  ConsumerState<ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends ConsumerState<ServerSettingsDialog> {
  late final TextEditingController _controller;
  String? _error;
  ServerCheck? _check;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(serverAddressProvider) ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final typed = _controller.text.trim();
    final target = typed.isEmpty ? ref.read(effectiveApiBaseUrlProvider) : normalizeServerAddress(typed);
    if (target == null) {
      setState(() {
        _error = 'Alamat tidak valid. Contoh: $serverAddressExample';
        _check = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _check = null;
      _checking = true;
    });
    final result = await ref.read(serverCheckerProvider)(target);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _check = result;
    });
  }

  Future<void> _save() async {
    final ok = await ref.read(serverAddressProvider.notifier).save(_controller.text);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = 'Alamat tidak valid. Contoh: $serverAddressExample');
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _reset() async {
    await ref.read(serverAddressProvider.notifier).reset();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final override = ref.watch(serverAddressProvider);
    final current = ref.watch(effectiveApiBaseUrlProvider);

    return AlertDialog(
      title: const Text('Alamat server'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              override == null ? 'Dipakai sekarang: $current (bawaan build)' : 'Dipakai sekarang: $current',
              style: const TextStyle(fontSize: 13, color: AppColors.textBody, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Alamat baru',
                hintText: '192.168.1.3:8082',
                errorText: _error,
                isDense: true,
              ),
              onChanged: (_) {
                if (_error == null && _check == null) return;
                setState(() {
                  _error = null;
                  _check = null;
                });
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 10),
            if (_checking)
              const Row(
                children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Flexible(child: Text('Menguji koneksi…', style: TextStyle(fontSize: 13))),
                ],
              ),
            if (_check != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _check!.message,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: _check!.ok ? AppColors.brandDark : AppColors.errorIcon,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              'HP dan komputer harus di Wi-Fi yang sama. Di komputer jalankan "npm run server:demo" '
              '(port 8082). Kosongkan kolom lalu tekan Bawaan untuk kembali ke ${AppConfig.apiBaseUrl}.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _checking ? null : _test, child: const Text('Tes koneksi')),
        TextButton(onPressed: _reset, child: const Text('Bawaan')),
        TextButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
