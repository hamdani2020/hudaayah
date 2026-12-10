import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/networking/dio_client.dart';
import '../../core/utils/external_link.dart';
import '../whats_new/data/changelog.dart';

/// Answer of `GET /app-config/?version=`: whether this app version is older than
/// the oldest one the backend still supports.
class AppUpdateInfo {
  final bool updateRequired;
  final String? updateUrl;

  const AppUpdateInfo({required this.updateRequired, this.updateUrl});

  factory AppUpdateInfo.fromJson(Map<String, dynamic> j) => AppUpdateInfo(
        updateRequired: j['update_required'] as bool? ?? false,
        updateUrl: j['update_url'] as String?,
      );
}

/// Checks the minimum supported version. Any failure (offline, older backend)
/// means "no prompt": this check must never get in the learner's way.
final appUpdateProvider = FutureProvider<AppUpdateInfo?>((ref) async {
  try {
    final version = (await ref.watch(appVersionProvider.future)).version;
    final resp = await ref
        .watch(dioProvider)
        .get('/app-config/', queryParameters: {'version': version});
    return AppUpdateInfo.fromJson((resp.data as Map).cast<String, dynamic>());
  } catch (_) {
    return null;
  }
});

/// Shows a gentle "please update" dialog once per launch when the backend asks
/// for a newer app. The learner can dismiss it.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  Future<void> _maybeShow() async {
    final info = await ref.read(appUpdateProvider.future);
    if (info == null || !info.updateRequired || !mounted) return;
    await showUpdateDialog(context, info);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('update_dialog'),
      title: const Text('A new version is ready'),
      content: const Text(
        'Please update Hudaayah to see the latest lessons and keep learning '
        'without interruption.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Not now'),
        ),
        if (info.updateUrl != null)
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              openExternalLink(context, info.updateUrl!);
            },
            child: const Text('Update'),
          ),
      ],
    ),
  );
}
