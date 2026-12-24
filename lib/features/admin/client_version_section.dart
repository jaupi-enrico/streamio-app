import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/tv.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import 'section_header.dart';

final clientVersionProvider =
    FutureProvider.autoDispose<ClientVersionPolicy>((ref) async {
  return ref.watch(settingsApiProvider).clientVersion();
});

/// Which app builds the server accepts, and the APK it hands them.
class ClientVersionSection extends ConsumerStatefulWidget {
  const ClientVersionSection({super.key});

  @override
  ConsumerState<ClientVersionSection> createState() =>
      _ClientVersionSectionState();
}

class _ClientVersionSectionState extends ConsumerState<ClientVersionSection> {
  bool _uploading = false;

  Future<void> _edit(ClientVersionPolicy policy) async {
    final next = await showDialog<ClientVersionPolicy>(
      context: context,
      builder: (context) => _PolicyDialog(policy: policy),
    );
    if (next == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => ref.read(settingsApiProvider).setClientVersion(next),
      successMessage: 'App version policy saved',
    );
    if (ok && mounted) ref.invalidate(clientVersionProvider);
  }

  Future<void> _upload() async {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Android package',
        extensions: ['apk'],
        mimeTypes: ['application/vnd.android.package-archive'],
      ),
    ]);
    if (file == null || !mounted) return;
    // Android's picker doesn't enforce the type on every device.
    if (!file.name.toLowerCase().endsWith('.apk')) {
      showToast(context, 'That is not an .apk file.', isError: true);
      return;
    }
    setState(() => _uploading = true);
    final ok = await runGuarded(
      context,
      () => ref.read(settingsApiProvider).uploadApk(file.path, file.name),
      successMessage: 'APK uploaded',
    );
    if (!mounted) return;
    if (ok) ref.invalidate(clientVersionProvider);
    setState(() => _uploading = false);
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(clientVersionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionHeader(
          'App version',
          subtitle: 'What this server tells the app about newer builds.',
          trailing: policy.hasValue
              ? IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit',
                  onPressed: () => _edit(policy.value!),
                )
              : null,
        ),
        policy.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => ListTile(
            title: Text(ErrorState.messageFor(error)),
            onTap: () => ref.invalidate(clientVersionProvider),
          ),
          data: (p) => Column(
            children: [
              ListTile(
                title: Text(
                  'Latest ${p.latest.isEmpty ? 'not set' : p.latest} · '
                  'oldest accepted '
                  '${p.minSupported.isEmpty ? 'not set' : p.minSupported}',
                ),
                subtitle: Text(p.enforce
                    ? 'Older builds are blocked.'
                    : 'Older builds are not blocked.'),
              ),
              // A TV box has no file picker to speak of.
              if (!isTv(context))
                ListTile(
                  leading: const Icon(Icons.upload_file),
                  title: Text(_uploading ? 'Uploading…' : 'Upload APK'),
                  subtitle: Text(p.apkUploadedAt == null
                      ? 'None hosted here. Set the latest version first.'
                      : 'Hosting ${p.apkVersion ?? '?'}, uploaded '
                          '${MaterialLocalizations.of(context).formatShortDate(p.apkUploadedAt!.toLocal())}'),
                  enabled: !_uploading,
                  onTap: _upload,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PolicyDialog extends StatefulWidget {
  const _PolicyDialog({required this.policy});

  final ClientVersionPolicy policy;

  @override
  State<_PolicyDialog> createState() => _PolicyDialogState();
}

class _PolicyDialogState extends State<_PolicyDialog> {
  late final _latest = TextEditingController(text: widget.policy.latest);
  late final _min = TextEditingController(text: widget.policy.minSupported);
  late final _url = TextEditingController(text: widget.policy.downloadUrl);
  late final _notes = TextEditingController(text: widget.policy.notes);
  late bool _enforce = widget.policy.enforce;
  String? _error;

  @override
  void dispose() {
    for (final c in [_latest, _min, _url, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    // Blocking people without telling them where the new build is would
    // strand them.
    if (_enforce && (_min.text.trim().isEmpty || _url.text.trim().isEmpty)) {
      setState(() => _error =
          'Blocking needs both an oldest accepted version and a download URL.');
      return;
    }
    Navigator.of(context).pop(ClientVersionPolicy(
      latest: _latest.text.trim(),
      minSupported: _min.text.trim(),
      downloadUrl: _url.text.trim(),
      notes: _notes.text.trim(),
      enforce: _enforce,
    ));
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label) => TextField(
          controller: c,
          autocorrect: false,
          decoration: InputDecoration(labelText: label),
        );

    return AlertDialog(
      title: const Text('App version policy'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(_latest, 'Latest version'),
            field(_min, 'Oldest accepted version'),
            field(_url, 'Download URL'),
            field(_notes, 'Message'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Block older builds'),
              subtitle: const Text('Includes this one, if it is older than '
                  'the oldest accepted version.'),
              value: _enforce,
              onChanged: (v) => setState(() => _enforce = v),
            ),
            if (_error != null)
              Text(_error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
