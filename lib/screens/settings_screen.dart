import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/fast_protocol.dart';
import '../services/backup_service.dart';
import '../services/notification_service.dart';
import '../state/fasting_controller.dart';
import '../widgets/protocol_picker.dart';
import '../widgets/tumbler_date_time_picker.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _showDebugTools = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FastingController>();
    final settings = controller.settings;
    final theme = Theme.of(context);
    final defaultProtocol = FastProtocol.resolve(
      settings.defaultProtocolId,
      customDurationMin: settings.customDurationMin,
    );

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            children: [
              GestureDetector(
                onLongPress: () {
                  setState(() {
                    _showDebugTools = !_showDebugTools;
                  });
                },
                child: Text(
                  'Settings',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Section 1: Fasting Preferences
              _buildSectionTitle(context, 'Fasting Preferences'),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: const Text('Fasting Patterns'),
                      subtitle: Text(defaultProtocol.label),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final picked = await ProtocolPicker.show(
                          context,
                          selectedProtocolId: settings.defaultProtocolId,
                          currentCustomDurationMin: settings.customDurationMin,
                        );
                        if (picked != null) {
                          await controller.updateDefaultProtocol(
                            picked.protocolId,
                            customDurationMin: picked.targetDurationMin,
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.bedtime_outlined),
                      title: const Text('Typical Bedtime'),
                      subtitle: Text(
                        settings.bedtimeMinutesOfDay != null
                            ? _formatBedtime(
                                context,
                                settings.bedtimeMinutesOfDay!,
                              )
                            : 'Not set',
                      ),
                      trailing: settings.bedtimeMinutesOfDay != null
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              tooltip: 'Clear bedtime',
                              onPressed: () => controller.updateBedtime(null),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final now = DateTime.now();
                        final initialMin =
                            settings.bedtimeMinutesOfDay ?? (23 * 60);
                        final initialDt = DateTime(
                          now.year,
                          now.month,
                          now.day,
                          initialMin ~/ 60,
                          initialMin % 60,
                        );
                        final picked = await TumblerDateTimePicker.showModal(
                          context,
                          title: 'Typical Bedtime',
                          initialDateTimeLocal: initialDt,
                          showDate: false,
                        );
                        if (picked != null) {
                          await controller.updateBedtime(
                            picked.hour * 60 + picked.minute,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section 2: Notifications
              _buildSectionTitle(context, 'Notifications'),
              _NotificationsCard(
                controller: controller,
                showDebugTools: _showDebugTools,
              ),
              const SizedBox(height: 16),

              // Section 3: Appearance
              _buildSectionTitle(context, 'Appearance'),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Theme Mode',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'dark',
                              icon: Icon(Icons.dark_mode_outlined),
                              label: Text('Dark'),
                            ),
                            ButtonSegment(
                              value: 'light',
                              icon: Icon(Icons.light_mode_outlined),
                              label: Text('Light'),
                            ),
                            ButtonSegment(
                              value: 'system',
                              icon: Icon(Icons.brightness_auto_outlined),
                              label: Text('System'),
                            ),
                          ],
                          selected: {settings.themeMode},
                          onSelectionChanged: (selection) {
                            controller.updateThemeMode(selection.first);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Section 4: Data & Family Backup
              _buildSectionTitle(context, 'Data & Family Backup'),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.upload_file_rounded),
                      title: const Text('Export Backup to your Files'),
                      subtitle: const Text(
                        'Save or share your fasting history and settings',
                      ),
                      onTap: () => _exportBackup(context, controller),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.download_rounded),
                      title: const Text('Import Backup from your Files'),
                      subtitle: const Text(
                        'Merge or restore from a backup file',
                      ),
                      onTap: () => _importBackup(context, controller),
                    ),
                    if (kDebugMode || _showDebugTools) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.bug_report_outlined),
                        title: const Text('Export Sample Month (Debug)'),
                        subtitle: const Text(
                          'Generate 30 days of 14:10, 16:8, and early-ended test fasts',
                        ),
                        onTap: () => _exportSampleBackup(context, controller),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section 5: About
              _buildSectionTitle(context, 'About'),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.timelapse_rounded,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Fast O'Clock",
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'v1.0.0',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'time to fast — a simple fasting tracker for beginners and pros alike.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '100% offline. Your data never leaves your device.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '© ${DateTime.now().year}. neurral and pinoy.dev',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatBedtime(BuildContext context, int minutesOfDay) {
    final time = TimeOfDay(
      hour: minutesOfDay ~/ 60,
      minute: minutesOfDay % 60,
    );
    return MaterialLocalizations.of(context).formatTimeOfDay(time);
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Future<void> _exportBackup(
    BuildContext context,
    FastingController controller,
  ) {
    final dateStamp = DateFormat('yyyyMMdd').format(DateTime.now());
    return _shareExportedJson(
      context,
      loadJson: controller.exportBackupJson,
      fileName: 'fast_oclock_backup_$dateStamp.json',
      subject: "Fast O'Clock Backup ($dateStamp)",
    );
  }

  Future<void> _exportSampleBackup(
    BuildContext context,
    FastingController controller,
  ) {
    final dateStamp = DateFormat('yyyyMMdd').format(DateTime.now());
    return _shareExportedJson(
      context,
      loadJson: controller.exportSampleMonthBackupJson,
      fileName: 'fast_oclock_sample_month_$dateStamp.json',
      subject: "Fast O'Clock Sample Month ($dateStamp)",
    );
  }

  Future<void> _shareExportedJson(
    BuildContext context, {
    required Future<String> Function() loadJson,
    required String fileName,
    required String subject,
  }) async {
    try {
      final jsonStr = await loadJson();
      final bytes = utf8.encode(jsonStr);

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: fileName,
              mimeType: 'application/json',
            ),
          ],
          subject: subject,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _importBackup(
    BuildContext context,
    FastingController controller,
  ) async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked.isEmpty) return;

      final jsonContent = await picked.first.xFile.readAsString();

      if (!context.mounted) return;
      final mode = await showDialog<BackupImportMode>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import Backup'),
          content: const Text(
            'Choose how to handle existing fasts on this device:',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () =>
                  Navigator.of(ctx).pop(BackupImportMode.replaceAll),
              child: const Text('Replace All'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(ctx).pop(BackupImportMode.mergeById),
              child: const Text('Merge (Recommended)'),
            ),
          ],
        ),
      );
      if (mode == null) return;

      final result = await controller.importBackupJson(jsonContent, mode: mode);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.summary)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }
}

class _NotificationsCard extends StatefulWidget {
  final FastingController controller;
  final bool showDebugTools;

  const _NotificationsCard({
    required this.controller,
    required this.showDebugTools,
  });

  @override
  State<_NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends State<_NotificationsCard>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _alertsEnabled = false;
  bool _exactAlarmsAllowed = false;
  int _pendingCount = 0;
  bool _sendingTest = false;

  NotificationService get _service => widget.controller.notificationService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    if (!_service.isInitialized) {
      if (!mounted) return;
      setState(() {
        _alertsEnabled = false;
        _exactAlarmsAllowed = false;
        _pendingCount = 0;
        _loading = false;
      });
      return;
    }
    final alerts = await _service.areNotificationsEnabled();
    final exact = await _service.canScheduleExactNotifications();
    final pending = await _service.pendingNotificationRequests();
    if (!mounted) return;
    setState(() {
      _alertsEnabled = alerts;
      _exactAlarmsAllowed = exact;
      _pendingCount = pending.length;
      _loading = false;
    });
  }

  Future<void> _sendTestNotification() async {
    if (_sendingTest) return;
    setState(() => _sendingTest = true);
    final res = await _service.sendTestNotification(scheduled: true);
    await _refreshStatus();
    if (!mounted) return;
    setState(() => _sendingTest = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  Widget _buildDiagnostics(ThemeData theme) {
    final lastError = _service.lastError;
    final statusText = _loading
        ? 'Checking notification status...'
        : 'Alerts: ${_alertsEnabled ? "Allowed" : "Off"} · '
            'Exact Alarms: ${_exactAlarmsAllowed ? "Allowed" : "Inexact"} · '
            'Pending: $_pendingCount';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Notification Diagnostics',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            statusText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last error: $lastError',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: _sendingTest ? null : _sendTestNotification,
            icon: const Icon(Icons.notification_add_outlined, size: 18),
            label: Text(_sendingTest ? 'Sending...' : 'Send Test (+10s)'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final settings = controller.settings;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Fasting Goal Reached'),
            subtitle: const Text(
              'Notify when your target fasting duration is complete',
            ),
            value: settings.notifyGoalReached,
            onChanged: (val) async {
              await controller.setNotifyGoalReached(val);
              await _refreshStatus();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.restaurant_outlined),
            title: const Text('Eating Window Ending'),
            subtitle: const Text(
              'Reminds you to start your next fast for protocols under 24h',
            ),
            value: settings.notifyEatingWindow,
            onChanged: (val) async {
              await controller.setNotifyEatingWindow(val);
              await _refreshStatus();
            },
          ),
          if (widget.showDebugTools) ...[
            const Divider(height: 1),
            _buildDiagnostics(theme),
          ],
        ],
      ),
    );
  }
}
