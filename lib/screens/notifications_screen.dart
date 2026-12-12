import 'package:flutter/material.dart';
import '../models/app_notification.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard_data.dart';
import '../widgets/round_back_button.dart';
import 'notification_tile.dart';

enum _Filter { all, unread, critical, warning, success }

extension on _Filter {
  String get label => switch (this) {
    _Filter.all => 'All',
    _Filter.unread => 'Unread',
    _Filter.critical => 'Critical',
    _Filter.warning => 'Warning',
    _Filter.success => 'Success',
  };

  bool matches(AppNotification n) => switch (this) {
    _Filter.all => true,
    _Filter.unread => !n.read,
    _Filter.critical => n.severity == NotifSeverity.critical,
    _Filter.warning => n.severity == NotifSeverity.warning,
    _Filter.success => n.severity == NotifSeverity.success,
  };
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _store = NotificationStore.instance;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) {
            final visible = _store.items.where(_filter.matches).toList();
            final today = visible.where((n) => isToday(n.createdAt)).toList();
            final earlier = visible
                .where((n) => !isToday(n.createdAt))
                .toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
                    children: [
                      const RoundBackButton(),
                      const SizedBox(width: 12),
                      Text('Notifications', style: AppTheme.heading(20)),
                      const Spacer(),
                      // Notification types + snooze
                      GestureDetector(
                        onTap: _openSettings,
                        child: Tooltip(
                          message: 'Notification settings',
                          child: Icon(
                            Icons.tune,
                            size: 20,
                            color: AppTheme.resolveColor(
                              AppColors.terracottaDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      GestureDetector(
                        onTap: _store.markAllRead,
                        child: Tooltip(
                          message: 'Mark all as read',
                          child: Icon(
                            Icons.done_all,
                            size: 20,
                            color: AppTheme.resolveColor(
                              AppColors.terracottaDark,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _Filter.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => _chip(_Filter.values[i]),
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: visible.isEmpty
                      ? _emptyState()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          children: [
                            if (today.isNotEmpty) _group('TODAY', today),
                            if (earlier.isNotEmpty) _group('EARLIER', earlier),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),

    );
  }

  // ---------------------------------------------------------------
  // Notification settings
  // ---------------------------------------------------------------

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => ListenableBuilder(
        // Switches and snooze update straight away while the sheet is open.
        listenable: _store,
        builder: (_, __) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.border),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Notification settings',
                        style: AppTheme.heading(18),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(sheetContext),
                      child: Icon(
                        Icons.close,
                        size: 20,
                        color: AppTheme.resolveColor(AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _sectionLabel('NOTIFICATION TYPES'),
                const SizedBox(height: 10),
                _typesCard(),
                const SizedBox(height: 22),
                _sectionLabel('SNOOZE'),
                const SizedBox(height: 10),
                _snoozeSection(sheetContext),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String s) => Text(
    s,
    style: AppTheme.body(
      11,
      weight: FontWeight.w800,
      color: AppTheme.resolveColor(AppColors.textMuted),
    ),
  );

  Widget _typesCard() {
    // The percent is how much of a budget is used when the alert is created
    // (NotificationStore.criticalFromPercent = 80).
    const rows = [
      (
        NotifSeverity.critical,
        '⚠️',
        'Critical',
        'Budget at 80% or more, or over the limit',
      ),
      (
        NotifSeverity.warning,
        '💡',
        'Warning',
        'Budget close to its limit (under 80%)',
      ),
      (
        NotifSeverity.success,
        '🎯',
        'Success',
        'Goals reached, weekly summary and good news',
      ),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
      ),
      child: Column(
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Text(r.$2, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.$3,
                          style: AppTheme.body(13, weight: FontWeight.w800),
                        ),
                        Text(
                          r.$4,
                          style: AppTheme.body(
                            11,
                            color: AppTheme.resolveColor(AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _store.isTypeEnabled(r.$1),
                    activeThumbColor: AppTheme.resolveColor(
                      AppColors.terracotta,
                    ),
                    onChanged: (v) => _store.setTypeEnabled(r.$1, v),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Pause new notifications for a while.
  Widget _snoozeSection(BuildContext ctx) {
    final until = _store.snoozedUntil;
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (until != null) ...[
          Text(
            'Snoozed until ${until.day} ${monthShort(until)}, '
            '${TimeOfDay.fromDateTime(until).format(ctx)}. '
            'No new notifications are created until then.',
            style: AppTheme.body(11, color: muted),
          ),
          TextButton(
            onPressed: _store.clearSnooze,
            child: Text(
              'Turn off snooze',
              style: AppTheme.body(
                12,
                weight: FontWeight.w800,
                color: AppTheme.resolveColor(AppColors.terracottaDark),
              ),
            ),
          ),
        ] else
          Text(
            'Pause new notifications for a while.',
            style: AppTheme.body(11, color: muted),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _snoozeChip('1 hour', const Duration(hours: 1))),
            const SizedBox(width: 10),
            Expanded(child: _snoozeChip('1 day', const Duration(days: 1))),
            const SizedBox(width: 10),
            Expanded(child: _snoozeChip('1 week', const Duration(days: 7))),
          ],
        ),
      ],
    );
  }

  Widget _snoozeChip(String label, Duration d) {
    return GestureDetector(
      onTap: () => _store.snooze(d),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
        ),
        child: Text(
          label,
          style: AppTheme.body(
            12,
            weight: FontWeight.w800,
            color: AppTheme.resolveColor(AppColors.text),
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    // Nothing at all vs. nothing matching the selected filter.
    if (_store.items.isEmpty || _filter == _Filter.all) {
      return const NotificationEmptyState();
    }
    return switch (_filter) {
      _Filter.unread => const NotificationEmptyState(
        title: 'No unread notifications',
        message: "You're all caught up!",
      ),
      _Filter.critical => const NotificationEmptyState(
        title: 'No critical alerts',
        message: 'Nothing needs urgent attention right now.',
      ),
      _Filter.warning => const NotificationEmptyState(
        title: 'No warnings',
        message: 'You have no spending warnings at the moment.',
      ),
      _Filter.success => const NotificationEmptyState(
        title: 'No success messages yet',
        message: 'Reached goals and budget resets will show up here.',
      ),
      _Filter.all => const NotificationEmptyState(),
    };
  }

  Widget _chip(_Filter f) {
    final selected = _filter == f;
    return GestureDetector(
      onTap: () => setState(() => _filter = f),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.resolveColor(AppColors.terracotta)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppTheme.resolveColor(AppColors.terracotta)
                : AppTheme.resolveColor(AppColors.border),
          ),
        ),
        child: Text(
          f.label,
          style: AppTheme.body(
            12,
            weight: FontWeight.w800,
            color: selected
                ? Colors.white
                : AppTheme.resolveColor(AppColors.text),
          ),
        ),
      ),
    );
  }

  Widget _group(String title, List<AppNotification> items) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTheme.body(
              11,
              weight: FontWeight.w800,
              color: AppTheme.resolveColor(AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.resolveColor(AppColors.border),
              ),
            ),
            child: Column(
              children: [
                for (final n in items)
                  NotificationTile(
                    n: n,
                    showActions: true,
                    onTap: () => _store.markRead(n.id),
                    onMarkRead: () => _store.markRead(n.id),
                    onDelete: () => _store.delete(n.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
