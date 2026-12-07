import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../models/recycle_bin_item.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';

class RecycleBinScreen extends ConsumerStatefulWidget {
  const RecycleBinScreen({super.key});

  @override
  ConsumerState<RecycleBinScreen> createState() => _RecycleBinScreenState();
}

class _RecycleBinScreenState extends ConsumerState<RecycleBinScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  String _formatDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return DateFormat('dd MMMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      return iso;
    }
  }

  List<RecycleBinEntry> _filterBin(List<RecycleBinEntry> all, String type) {
    final q = _search.trim().toLowerCase();
    return all.where((e) {
      if (e.recordType != type) return false;
      if (q.isEmpty) return true;
      return e.recordName.toLowerCase().contains(q) ||
          e.recordId.toLowerCase().contains(q) ||
          e.deletedBy.toLowerCase().contains(q) ||
          e.sourceModule.toLowerCase().contains(q) ||
          e.subtitle.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _restore(RecycleBinEntry entry) async {
    final auth = ref.read(pinAuthProvider);
    final res = await ref.read(inventoryServiceProvider).restoreFromRecycleBin(
          entry.id,
          restoredBy: auth.userName,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            res.success ? AppColors.accentEmerald : AppColors.dangerRose,
        content: Text(
          res.success
              ? 'Restored "${entry.recordName}" to ${entry.sourceModule}!'
              : (res.error ?? 'Failed to restore item.'),
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _permanentDelete(RecycleBinEntry entry) async {
    final auth = ref.read(pinAuthProvider);
    if (!auth.isAdmin) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(LucideIcons.triangleAlert,
                color: AppColors.dangerRose, size: 22),
            const SizedBox(width: 8),
            Text(
              'Permanent Deletion',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                color: AppColors.dangerRose,
              ),
            ),
          ],
        ),
        content: Text(
          'Permanently erase "${entry.recordName}" (${entry.recordId}) from Cloud Firestore?\n\n'
          'This action CANNOT be undone. The record will never reappear after refresh or reinstall. An immutable audit log entry will be kept.',
          style: GoogleFonts.inter(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerRose,
              foregroundColor: Colors.white,
            ),
            child: const Text('Permanently Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final res = await ref
        .read(inventoryServiceProvider)
        .permanentlyDeleteFromRecycleBin(
          entry.id,
          adminName: auth.userName,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            res.success ? AppColors.textPrimary : AppColors.dangerRose,
        content: Text(
          res.success
              ? 'Permanently deleted "${entry.recordName}" & logged to Audit Trail.'
              : (res.error ?? 'Permanent deletion failed.'),
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bin = ref.watch(recycleBinListProvider);
    final audits = ref.watch(auditLogsListProvider);
    final isAdmin = ref.watch(pinAuthProvider).isAdmin;

    final invoices = _filterBin(bin, 'invoice');
    final items = _filterBin(bin, 'item');
    final txs = _filterBin(bin, 'transaction');
    final filteredAudits = audits.where((a) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return a.recordName.toLowerCase().contains(q) ||
          a.recordId.toLowerCase().contains(q) ||
          a.performedBy.toLowerCase().contains(q) ||
          a.action.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recycle Bin & Audit Logs',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              'Restore deleted records or permanently purge (Admin Only)',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          labelColor: AppColors.accentEmerald,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.accentEmerald,
          labelStyle: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
          tabs: [
            Tab(text: 'Invoices (${invoices.length})'),
            Tab(text: 'Items / Products (${items.length})'),
            Tab(text: 'Transactions (${txs.length})'),
            Tab(text: 'Audit Logs (${filteredAudits.length})'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search by ID, name, module, or user...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildBinList(invoices, isAdmin, 'No deleted invoices in Recycle Bin.'),
                _buildBinList(items, isAdmin, 'No deleted items in Recycle Bin.'),
                _buildBinList(txs, isAdmin, 'No deleted transactions in Recycle Bin.'),
                _buildAuditList(filteredAudits, isAdmin),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBinList(
      List<RecycleBinEntry> entries, bool isAdmin, String emptyText) {
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.trash2, size: 42, color: AppColors.slate400),
            const SizedBox(height: 10),
            Text(
              emptyText,
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final e = entries[idx];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.roseSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      e.recordType == 'invoice'
                          ? LucideIcons.fileText
                          : e.recordType == 'item'
                              ? LucideIcons.package
                              : LucideIcons.arrowLeftRight,
                      size: 18,
                      color: AppColors.dangerRose,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.recordName,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (e.subtitle.isNotEmpty)
                          Text(
                            e.subtitle,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.slate100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      e.recordId,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _metaChip(LucideIcons.folder, 'Deleted from: ${e.sourceModule}'),
                  _metaChip(LucideIcons.user, 'Deleted by: ${e.deletedBy}'),
                  _metaChip(
                      LucideIcons.calendar, 'Deleted on: ${_formatDate(e.deletedAt)}'),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isAdmin)
                    FilledButton.icon(
                      onPressed: () => _restore(e),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentEmerald,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(LucideIcons.rotateCcw, size: 15),
                      label: const Text('Restore'),
                    ),
                  if (isAdmin) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _permanentDelete(e),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.dangerRose,
                        side: const BorderSide(color: AppColors.dangerRose),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(LucideIcons.trash2, size: 15),
                      label: const Text('Permanent Delete'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _deleteSingleAuditLog(AuditLogEntry log) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete Audit Log?',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            color: AppColors.dangerRose,
          ),
        ),
        content: Text(
          'Remove audit record for "${log.recordName}" (${log.recordId})?',
          style: GoogleFonts.inter(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerRose,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete Log'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(inventoryServiceProvider).deleteAuditLog(log.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.textPrimary,
        content: Text(
          'Audit log deleted.',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _clearAllAuditLogs(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(LucideIcons.triangleAlert,
                color: AppColors.dangerRose, size: 22),
            const SizedBox(width: 8),
            Text(
              'Clear All Audit Logs?',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                color: AppColors.dangerRose,
              ),
            ),
          ],
        ),
        content: Text(
          'This will permanently clear all $count audit log entr${count == 1 ? 'y' : 'ies'} from Cloud Firestore. Continue?',
          style: GoogleFonts.inter(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerRose,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear All Logs'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final res = await ref.read(inventoryServiceProvider).clearAllAuditLogs();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.textPrimary,
        content: Text(
          'Cleared ${res.data ?? count} audit log(s).',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildAuditList(List<AuditLogEntry> logs, bool isAdmin) {
    if (logs.isEmpty) {
      return Center(
        child: Text(
          'No permanent deletion or restore audit events yet.',
          style: GoogleFonts.inter(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Column(
      children: [
        if (isAdmin)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${logs.length} audit log record(s)',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _clearAllAuditLogs(logs.length),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.dangerRose,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(LucideIcons.trash2, size: 14),
                  label: Text(
                    'Clear Audit Logs',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, idx) {
              final log = logs[idx];
              final isPurge = log.action == 'PERMANENT_DELETE';
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isPurge ? AppColors.roseSoft : AppColors.emerald50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isPurge ? 'PURGED' : log.action,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isPurge
                              ? AppColors.dangerRose
                              : AppColors.accentEmerald,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${log.recordName} (${log.recordId})',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'By: ${log.performedBy} • Module: ${log.sourceModule} • ${_formatDate(log.timestamp)}',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (log.details.isNotEmpty)
                            Text(
                              log.details,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (isAdmin)
                      IconButton(
                        tooltip: 'Delete Audit Log',
                        onPressed: () => _deleteSingleAuditLog(log),
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 16,
                          color: AppColors.dangerRose,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
