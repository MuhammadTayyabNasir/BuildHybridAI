import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../models/packing_entry_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../ui/pma_ui.dart';
import '../../../core/previews/theme_preview.dart';

class EntryRow extends StatelessWidget {
  final PackingEntryModel entry;
  final Color sectionColor;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const EntryRow({
    super.key,
    required this.entry,
    required this.sectionColor,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  Widget _statusPill(String label, String status) {
    final description = switch (status) {
      'green' => 'Normal',
      'yellow' => 'Warning',
      _ => 'Alert',
    };
    return Semantics(
      label: '$label, $description',
      excludeSemantics: true,
      child: TrendPill(
        label: label,
        color: Pma.status(
          status == 'green' || status == 'yellow' ? status : 'red',
        ),
      ),
    );
  }

  String _leakColor(String status) {
    if (status == 'minor') return 'yellow';
    if (status == 'major') return 'red';
    return 'green';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final isViewer = auth.user?.isViewer == true;
    final date = DateFormat('dd MMM').format(entry.createdAt);
    final isNight = entry.shift == 'night';

    return PmaCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.productName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Pma.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TrendPill(
                          label: 'M${entry.machineNumber}',
                          color: sectionColor,
                        ),
                        Text(
                          'Rs.${entry.price.toStringAsFixed(0)} · $date',
                          style: const TextStyle(
                            color: Pma.inkSoft,
                            fontSize: 12,
                          ),
                        ),
                        Icon(
                          isNight ? Icons.nightlight_round : Icons.wb_sunny,
                          size: 14,
                          color: isNight ? Pma.inkSoft : Pma.warn,
                          semanticLabel: isNight
                              ? 'Night shift'
                              : 'Morning shift',
                        ),
                        if (!entry.isSynced)
                          const Icon(
                            Icons.cloud_upload_outlined,
                            size: 14,
                            color: Pma.warn,
                            semanticLabel: 'Pending upload',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!isViewer) ...[
                IconButton(
                  tooltip: 'Edit',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: Pma.inkSoft,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  icon: const Icon(Icons.more_vert, color: Pma.inkSoft),
                  onSelected: (_) => onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete', style: TextStyle(color: Pma.bad)),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _statusPill('Weight', entry.weightStatus),
              _statusPill('Leakage', _leakColor(entry.leakageStatus)),
              _statusPill(
                'Printing',
                entry.printingStatus == 'okay'
                    ? 'green'
                    : (entry.printingColor ?? 'red'),
              ),
              _statusPill(
                'Moisture',
                entry.moistureStatus == 'na' ? 'green' : entry.moistureStatus,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Preview ─────────────────────────────────────────────────────────────
@ThemePreview(name: 'Entry Row')
Widget previewEntryRow() => Scaffold(
  body: EntryRow(
    entry: PackingEntryModel(
      id: '1',
      machineId: 'm1',
      machineNumber: 1,
      section: 'chips',
      productId: 'p1',
      productName: 'Sample Chips',
      price: 50.0,
      shift: 'morning',
      operatorId: 'o1',
      operatorName: 'John Doe',
      dateCodingManufacture: DateTime.now(),
      dateCodingExpiry: DateTime.now(),
      grossWeight: 50.0,
      weightStatus: 'green',
      printingStatus: 'okay',
      leakageStatus: 'green',
      moistureStatus: 'green',
      isSynced: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
    sectionColor: Pma.ember,
    onTap: () {},
    onEdit: () {},
    onDelete: () {},
  ),
);
