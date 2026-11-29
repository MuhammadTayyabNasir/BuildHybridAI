import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/sections.dart';
import '../../../models/temp_humidity_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/local_storage_service.dart';
import '../../../services/th_threshold_service.dart';
import '../../../widgets/offline_banner.dart';

import 'temp_humidity_excel_screen.dart';
import 'temp_humidity_form_screen.dart';
import '../../../ui/pma_ui.dart';

class TempHumidityScreen extends StatefulWidget {
  final SectionInfo section;
  final bool embedded;
  final VoidCallback? onReportsChanged;

  const TempHumidityScreen({
    super.key,
    required this.section,
    this.embedded = false,
    this.onReportsChanged,
  });

  @override
  State<TempHumidityScreen> createState() => _TempHumidityScreenState();
}

class _TempHumidityScreenState extends State<TempHumidityScreen> {
  List<TempHumidityReport> _reports = [];
  bool _loading = true;
  late final auth = context.read<AuthProvider>();

  String? _thShift;
  DateTime? _thFrom;
  DateTime? _thTo;

  List<TempHumidityReport> get _filtered {
    return _reports.where((r) {
      if (_thShift != null && r.shift != _thShift) return false;
      if (_thFrom != null && r.date.isBefore(_thFrom!)) return false;
      if (_thTo != null && r.date.isAfter(_thTo!)) return false;
      return true;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _thFrom = _startOfDay(now);
    _thTo = _endOfDay(now);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!context.mounted) return;
    final local = context.read<LocalStorageService>();
    final cached = local.getTempHumidityReports(sectionId: widget.section.id)
      ..sort((a, b) => b.date.compareTo(a.date));

    setState(() {
      _reports = cached;
      _loading = false;
    });
    widget.onReportsChanged?.call();
  }

  Future<void> _openReport(TempHumidityReport? existing) async {
    final isWide = MediaQuery.of(context).size.width > 700;
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString('input_mode') ?? 'auto';
    final useExcel = mode == 'excel' || (mode == 'auto' && isWide);

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => useExcel
            ? TempHumidityExcelScreen(
                section: widget.section,
                existing: existing,
              )
            : TempHumidityFormScreen(
                section: widget.section,
                existing: existing,
              ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final isViewer = auth.user?.isViewer == true;

    return Scaffold(
      backgroundColor: Pma.canvas,
      appBar: widget.embedded
          ? null
          : PmaAppBar(
              title: Text(
                'Temp & Humidity — ${widget.section.name}',
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _load,
                  tooltip: 'Refresh',
                ),
              ],
            ),
      body: PmaFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.embedded) ...[
              const OfflineBanner(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: PmaCard(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.section.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 22,
                                color: Pma.ink,
                              ),
                            ),
                            const Text(
                              'Temperature & humidity',
                              style: TextStyle(color: Pma.inkSoft),
                            ),
                          ],
                        ),
                      ),
                      Pma3d(widget.section.art, size: 84),
                    ],
                  ),
                ),
              ),
            ],
            Expanded(child: _content()),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: Pma.ink,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: isViewer ? null : const Icon(Icons.add),
        label: Text(isViewer ? 'Not Allowed' : 'New Report'),
        onPressed: isViewer ? () {} : () => _openReport(null),
      ),
    );
  }

  Widget _content() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_reports.isEmpty) return _emptyState();
    final filtered = _filtered;
    return Column(
      children: [
        _filterBar(),
        Expanded(child: filtered.isEmpty ? _noMatch() : _buildList(filtered)),
      ],
    );
  }

  static DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _endOfDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  bool get _thIsSingleDay =>
      _thFrom != null &&
      _thTo != null &&
      _thFrom!.year == _thTo!.year &&
      _thFrom!.month == _thTo!.month &&
      _thFrom!.day == _thTo!.day;
  bool get _thIsToday {
    if (!_thIsSingleDay) return false;
    final now = DateTime.now();
    return _thFrom!.year == now.year &&
        _thFrom!.month == now.month &&
        _thFrom!.day == now.day;
  }

  String get _thDateLabel {
    if (_thFrom == null) return 'All time';
    if (_thIsSingleDay) {
      return _thIsToday ? 'Today' : DateFormat('EEE, dd MMM').format(_thFrom!);
    }
    return '${DateFormat('dd MMM').format(_thFrom!)} – ${DateFormat('dd MMM').format(_thTo!)}';
  }

  void _setThDay(DateTime day) => setState(() {
    _thFrom = _startOfDay(day);
    _thTo = _endOfDay(day);
  });

  void _thPrevDay() {
    final b = _thFrom ?? DateTime.now();
    _setThDay(DateTime(b.year, b.month, b.day - 1));
  }

  void _thNextDay() {
    final b = _thFrom ?? DateTime.now().subtract(const Duration(days: 1));
    final n = DateTime(b.year, b.month, b.day + 1);
    if (n.isAfter(DateTime.now())) return;
    _setThDay(n);
  }

  void _thAllTime() => setState(() {
    _thFrom = null;
    _thTo = null;
  });

  void _thDateMenu() {
    final now = DateTime.now();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.today),
              title: const Text('Today'),
              onTap: () {
                Navigator.pop(ctx);
                _setThDay(now);
              },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Yesterday'),
              onTap: () {
                Navigator.pop(ctx);
                _setThDay(now.subtract(const Duration(days: 1)));
              },
            ),
            ListTile(
              leading: const Icon(Icons.date_range),
              title: const Text('Custom date range'),
              onTap: () {
                Navigator.pop(ctx);
                _pickThRange();
              },
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive),
              title: const Text('All time'),
              onTap: () {
                Navigator.pop(ctx);
                _thAllTime();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    final canNext = _thFrom != null && !_thIsToday && _thIsSingleDay;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous day',
            icon: const Icon(Icons.chevron_left, size: 20),
            visualDensity: VisualDensity.compact,
            onPressed: _thPrevDay,
          ),
          Expanded(
            child: TextButton(
              onPressed: _thDateMenu,
              style: TextButton.styleFrom(
                foregroundColor: Pma.ink,
                backgroundColor: Pma.card,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 12),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _thDateLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 14),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next day',
            icon: const Icon(Icons.chevron_right, size: 20),
            visualDensity: VisualDensity.compact,
            onPressed: canNext ? _thNextDay : null,
          ),
          _thChip('All', null, 'All shifts'),
          const SizedBox(width: 4),
          _thChip('☀', 'morning', 'Morning shift'),
          const SizedBox(width: 4),
          _thChip('🌙', 'night', 'Night shift'),
        ],
      ),
    );
  }

  Widget _thChip(String label, String? value, String tooltip) {
    final selected = _thShift == value;
    return ChoiceChip(
      tooltip: tooltip,
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: Pma.card,
      selectedColor: Pma.ink,
      shape: const StadiumBorder(),
      side: BorderSide.none,
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : Pma.inkSoft,
      ),
      onSelected: (_) => setState(() => _thShift = value),
    );
  }

  Future<void> _pickThRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: _thFrom != null && _thTo != null
          ? DateTimeRange(start: _thFrom!, end: _thTo!)
          : null,
    );
    if (range != null && context.mounted) {
      setState(() {
        _thFrom = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        _thTo = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
          23,
          59,
          59,
        );
      });
    }
  }

  Widget _noMatch() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 64),
        child: PmaEmpty(
          image: 'empty_entries',
          title: 'No reports match the filter',
          action: TextButton(
            onPressed: () => setState(() {
              _thFrom = null;
              _thTo = null;
              _thShift = null;
            }),
            style: TextButton.styleFrom(foregroundColor: Pma.ember),
            child: const Text('Clear filters'),
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 64),
        child: PmaEmpty(
          image: 'today_hero',
          title: 'No reports yet',
          message: 'Tap + to log today\'s temperature & humidity',
          action: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Pma.ink,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.add),
            label: const Text('New Report'),
            onPressed: () => _openReport(null),
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<TempHumidityReport> reports) {
    final isViewer = context.read<AuthProvider>().user?.isViewer == true;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      itemCount: reports.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final report = reports[i];
        final rowWidget = _reportCard(report, isViewer);

        if (isViewer) return rowWidget;

        return Dismissible(
          key: ValueKey(report.id),
          background: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 24),
            color: Pma.ember,
            child: const Icon(Icons.edit, color: Colors.white),
          ),
          secondaryBackground: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            color: Pma.bad,
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          confirmDismiss: (dir) async {
            if (dir == DismissDirection.startToEnd) {
              _openReport(report);
              return false;
            }
            return await showDialog<bool>(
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
                    style: TextButton.styleFrom(foregroundColor: Pma.bad),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
          },
          onDismissed: (dir) {
            if (dir == DismissDirection.endToStart) {
              context.read<LocalStorageService>().deleteTempHumidityReport(
                report.id,
              );
              _load();
            }
          },
          child: rowWidget,
        );
      },
    );
  }

  Widget _reportCard(TempHumidityReport report, bool isViewer) {
    final isNight = report.shift == 'night';
    final temps = report.rows
        .map((row) => row.temperature)
        .whereType<double>()
        .toList();
    final humidity = report.rows
        .map((row) => row.humidity)
        .whereType<double>()
        .toList();
    final avgTemp = temps.isEmpty
        ? null
        : temps.fold(0.0, (sum, value) => sum + value) / temps.length;
    final avgHumidity = humidity.isEmpty
        ? null
        : humidity.fold(0.0, (sum, value) => sum + value) / humidity.length;
    final threshold = context.read<ThThresholdService>().forSection(
      report.sectionId,
    );

    return PmaCard(
      padding: const EdgeInsets.all(14),
      onTap: () => _showDetail(report),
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
                      DateFormat('dd MMM').format(report.date),
                      style: const TextStyle(
                        color: Pma.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${isNight ? 'Night' : 'Morning'} · ${report.rows.length} ${report.rows.length == 1 ? 'reading' : 'readings'}',
                          style: const TextStyle(
                            color: Pma.inkSoft,
                            fontSize: 12,
                          ),
                        ),
                        Icon(
                          report.isSynced ? Icons.cloud_done : Icons.cloud_off,
                          size: 14,
                          color: report.isSynced ? Pma.good : Pma.warn,
                          semanticLabel: report.isSynced
                              ? 'Synced'
                              : 'Pending upload',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!isViewer) ...[
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => _openReport(report),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: Pma.inkSoft,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _deleteReport(report),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: Pma.bad,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              TrendPill(
                label:
                    'Avg temp · ${avgTemp == null ? '—' : '${avgTemp.toStringAsFixed(1)} °C'}',
                color: avgTemp == null
                    ? Pma.inkSoft
                    : Pma.status(threshold.classifyTemp(avgTemp)),
              ),
              TrendPill(
                label:
                    'Avg humidity · ${avgHumidity == null ? '—' : '${avgHumidity.toStringAsFixed(1)}%'}',
                color: avgHumidity == null
                    ? Pma.inkSoft
                    : Pma.status(threshold.classifyHumidity(avgHumidity)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showDetail(TempHumidityReport report) {
    final shiftLabel = report.shift == 'morning' ? '☀️ Morning' : '🌙 Night';
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: const BoxDecoration(
                  gradient: Pma.heroGradient,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${DateFormat('dd MMM yyyy').format(report.date)} · $shiftLabel',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              if (report.rows.isEmpty)
                const Expanded(
                  child: Center(child: Text('No readings in this report')),
                )
              else
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: DataTable(
                        columnSpacing: 14,
                        headingRowHeight: 34,
                        dataRowMinHeight: 30,
                        dataRowMaxHeight: 30,
                        columns: const [
                          DataColumn(
                            label: Text('Time', style: TextStyle(fontSize: 11)),
                          ),
                          DataColumn(
                            label: Text(
                              'Temp °C',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Hum %',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              'Section',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                          DataColumn(
                            label: Text('QC', style: TextStyle(fontSize: 11)),
                          ),
                          DataColumn(
                            label: Text(
                              'Remarks',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                        rows: report.rows
                            .map(
                              (r) => DataRow(
                                cells: [
                                  DataCell(
                                    Text(
                                      r.time,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      r.temperature != null
                                          ? r.temperature!.toStringAsFixed(1)
                                          : '—',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      r.humidity != null
                                          ? r.humidity!.toStringAsFixed(1)
                                          : '—',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      r.section,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      r.verifiedByQc,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      r.remarks,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ],
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (auth.user?.isViewer != true)
                      TextButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 15),
                        label: const Text('Edit'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openReport(report);
                        },
                      ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteReport(TempHumidityReport report) async {
    final ok = await showDialog<bool>(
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
            style: TextButton.styleFrom(foregroundColor: Pma.bad),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<LocalStorageService>().deleteTempHumidityReport(
        report.id,
      );
      _load();
    }
  }
}

// Keeping original alias for backward compatibility[cite: 11]
typedef TempHumidityEntryScreen = TempHumidityExcelScreen;
