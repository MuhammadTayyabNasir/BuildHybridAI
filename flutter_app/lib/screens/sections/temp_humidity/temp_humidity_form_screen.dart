import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/sections.dart';
import '../../../models/temp_humidity_model.dart';
import '../../../models/th_threshold_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/th_sync.dart';
import '../../../services/th_threshold_service.dart';
import '../../../widgets/offline_banner.dart';

import 'controllers/th_row_controller.dart';
import '../widgets/entry_form_components.dart';
import '../../../ui/pma_ui.dart';
import '../../../core/utils/safe_number.dart';

class TempHumidityFormScreen extends StatefulWidget {
  final SectionInfo section;
  final TempHumidityReport? existing;

  const TempHumidityFormScreen({
    super.key,
    required this.section,
    this.existing,
  });

  @override
  State<TempHumidityFormScreen> createState() => _TempHumidityFormScreenState();
}

class _TempHumidityFormScreenState extends State<TempHumidityFormScreen> {
  late DateTime _date;
  late String _shift;
  late List<THRowController> _rows;
  bool _saving = false;
  bool _isDirty = false;

  bool get isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _date = DateTime.now();
    // Defaulting safely if ShiftHelper isn't strictly imported
    _shift = DateTime.now().hour < 18 ? 'morning' : 'night';

    if (isEdit) {
      final e = widget.existing!;
      _date = e.date;
      _shift = e.shift;
      _rows = e.rows.map((r) => THRowController.fromRow(r)).toList();
    } else {
      _rows = [];
    }
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _addRow() {
    final row = THRowController();
    row.time.text = DateFormat('HH:mm').format(DateTime.now());
    setState(() {
      _isDirty = true;
      _rows.add(row);
    });
  }

  void _removeRow(int index) {
    setState(() {
      _isDirty = true;
      _rows[index].dispose();
      _rows.removeAt(index);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() {
        _isDirty = true;
        _date = picked;
      });
    }
  }

  Future<void> _save() async {
    final auth = context.read<AuthProvider>();
    if (auth.user?.isViewer == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You are not allowed to edit'),
          backgroundColor: AppColors.redDark,
        ),
      );
      return;
    }
    if (_rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one reading'),
          backgroundColor: AppColors.redDark,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final qcName = auth.user?.username ?? '';
      final id = isEdit ? widget.existing!.id : TempHumidityReport.generateId();
      final report = TempHumidityReport(
        id: id,
        sectionId: widget.section.id,
        date: TempHumidityReport.dayOf(_date),
        shift: _shift,
        rows: _rows.map((r) => r.toRow(widget.section.name, qcName)).toList(),
        preparedBy: qcName,
        isSynced: false,
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await saveTempHumidityLocalFirst(context, report);
      if (mounted) Navigator.pop(context);
    } finally {
      if (context.mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Report?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redDark),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await deleteTempHumidityLocalFirst(context, widget.existing!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const color = Pma.flame;
    final auth = context.watch<AuthProvider>();
    final qcName = auth.user?.username ?? '';
    final thresholdSvc = context.read<ThThresholdService>();

    return ValueListenableBuilder<Map<String, ThThreshold>>(
      valueListenable: thresholdSvc.current,
      builder: (context, _, _) {
        final threshold = thresholdSvc.forSection(widget.section.id);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (!_isDirty) {
              Navigator.of(context).pop();
              return;
            }
            final discard = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Discard changes?'),
                content: const Text('You have unsaved changes.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.redDark,
                    ),
                    child: const Text('Discard'),
                  ),
                ],
              ),
            );
            if (discard == true && context.mounted) Navigator.of(context).pop();
          },
          child: Scaffold(
            backgroundColor: Pma.canvas,
            appBar: PmaAppBar(
              title: Text(
                '${widget.section.name} — T&H Report',
                style: const TextStyle(color: Colors.black),
              ),
              actions: [
                if (isEdit)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.black),
                    tooltip: 'Delete',
                    onPressed: _delete,
                  ),
                TextButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.black,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'SAVE',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: Pma.ink,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.add),
              label: const Text('Add Reading'),
              onPressed: _addRow,
            ),
            bottomNavigationBar: SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Pma.ink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Save Report'),
              ),
            ),
            body: Column(
              children: [
                const OfflineBanner(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      GestureDetector(
                        onTap: _pickDate,
                        child: _chip(
                          Icons.calendar_today,
                          DateFormat('dd MMM yyyy').format(_date),
                          color,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() {
                          _isDirty = true;
                          _shift = _shift == 'morning' ? 'night' : 'morning';
                        }),
                        child: _chip(
                          _shift == 'morning'
                              ? Icons.wb_sunny
                              : Icons.nights_stay,
                          _shift == 'morning' ? '☀️ Morning' : '🌙 Night',
                          color,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: PmaCard(
                    color: Pma.card,
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chip(Icons.person_outline, 'QC: $qcName', color),
                        _chip(
                          Icons.factory_outlined,
                          'Section: ${widget.section.name}',
                          color,
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _rows.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            child: PmaEmpty(
                              image: 'empty_entries',
                              title: 'No readings yet',
                              size: 110,
                              action: TextButton.icon(
                                icon: const Icon(Icons.add),
                                label: const Text('Add first reading'),
                                onPressed: _addRow,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                          itemCount: _rows.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 16),
                          itemBuilder: (_, i) =>
                              _buildFormRow(i, color, threshold),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Pma.ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                color: Pma.ink,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormRow(int index, Color color, ThThreshold threshold) {
    final row = _rows[index];
    final tempVal = parseFinite(row.temperature.text);
    final tempStatus = tempVal == null ? null : threshold.classifyTemp(tempVal);
    final humVal = parseFinite(row.humidity.text);
    final humStatus = humVal == null
        ? null
        : threshold.classifyHumidity(humVal);

    String? tempError() => switch (tempStatus) {
      'yellow' =>
        'Warning: ${threshold.tempGreenMax.toStringAsFixed(0)}–${threshold.tempYellowMax.toStringAsFixed(0)}°C band',
      'red' => 'Alert: above ${threshold.tempYellowMax.toStringAsFixed(0)}°C',
      _ => null,
    };
    String? humError() => switch (humStatus) {
      'yellow' =>
        'Warning: ${threshold.humGreenMax.toStringAsFixed(0)}–${threshold.humYellowMax.toStringAsFixed(0)}% band',
      'red' => 'Alert: above ${threshold.humYellowMax.toStringAsFixed(0)}%',
      _ => null,
    };

    return PmaCard(
      color: Pma.card,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Pma.canvas,
                foregroundColor: Pma.ink,
                child: Icon(Icons.thermostat_outlined),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  'Reading ${index + 1}',
                  style: const TextStyle(
                    color: Pma.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(
                  Icons.remove_circle_outline,
                  color: AppColors.red,
                  size: 20,
                ),
                onPressed: () => _removeRow(index),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FormFieldLabel(
            label: 'Time',
            child: TextField(
              controller: row.time,
              decoration: const InputDecoration(hintText: 'HH:MM'),
              onChanged: (_) => setState(() => _isDirty = true),
            ),
          ),
          const SizedBox(height: 12),
          _readingField(
            'Temperature',
            row.temperature,
            '°C',
            tempStatus,
            tempError(),
            signed: true,
          ),
          const SizedBox(height: 12),
          _readingField('Humidity', row.humidity, '%', humStatus, humError()),
          const SizedBox(height: 12),
          FormFieldLabel(
            label: 'Remarks',
            child: TextField(
              controller: row.remarks,
              maxLines: 2,
              decoration: const InputDecoration(hintText: 'Optional notes'),
              onChanged: (_) => setState(() => _isDirty = true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _readingField(
    String label,
    TextEditingController controller,
    String unit,
    String? status,
    String? detail, {
    bool signed = false,
  }) {
    return FormFieldLabel(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            keyboardType: TextInputType.numberWithOptions(
              decimal: true,
              signed: signed,
            ),
            decoration: InputDecoration(suffixText: unit),
            onChanged: (_) => setState(() => _isDirty = true),
          ),
          if (status != null) ...[
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Chip(
                shape: const StadiumBorder(),
                backgroundColor: Pma.status(status).withValues(alpha: 0.15),
                label: Text(
                  detail ?? 'Normal',
                  style: const TextStyle(color: Pma.ink),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
