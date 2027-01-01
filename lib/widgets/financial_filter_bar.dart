import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/api_service.dart';
import '../services/data_sync_notifier.dart';
import '../services/financial_filters.dart';

export '../services/financial_filters.dart';

class FinancialFilterBar extends StatefulWidget {
  const FinancialFilterBar({super.key});

  @override
  State<FinancialFilterBar> createState() => _FinancialFilterBarState();
}

class _FinancialFilterBarState extends State<FinancialFilterBar> {
  List<GroupModel> _sites = [];
  String? _siteId = FinancialFilters.siteId;
  DateTime? _from = FinancialFilters.from;
  DateTime? _to = FinancialFilters.to;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSites();
    DataSyncNotifier.instance.addListener(_loadSites);
    FinancialFilters.revision.addListener(_sync);
  }

  @override
  void dispose() {
    DataSyncNotifier.instance.removeListener(_loadSites);
    FinancialFilters.revision.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    if (mounted) {
      setState(() {
        _siteId = FinancialFilters.siteId;
        _from = FinancialFilters.from;
        _to = FinancialFilters.to;
      });
    }
  }

  Future<void> _loadSites() async {
    final sites = await ApiService.getGroups();
    if (mounted) {
      setState(() {
        _sites = sites;
        if (_siteId != null && !sites.any((site) => site.id == _siteId)) _siteId = null;
        _loading = false;
      });
    }
  }

  Future<void> _pickDate(bool start) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (start ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2000), lastDate: DateTime(2100),
    );
    if (value != null && mounted) setState(() { if (start) { _from = value; } else { _to = value; } });
  }

  String _label(DateTime? date, String fallback) => date == null
      ? fallback : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 210, child: DropdownButtonFormField<String>(
            key: ValueKey(_siteId),
            isExpanded: true,
            value: _sites.any((site) => site.id == _siteId) ? _siteId : null,
            decoration: const InputDecoration(labelText: 'Site Name', border: OutlineInputBorder(), isDense: true),
            hint: Text(_loading ? 'Loading sites...' : 'All sites'),
            items: [const DropdownMenuItem(value: '', child: Text('All sites')),
              ..._sites.map((site) => DropdownMenuItem(value: site.id, child: Text(site.name, overflow: TextOverflow.ellipsis)))],
            onChanged: (value) => setState(() => _siteId = value?.isEmpty == true ? null : value),
          )),
          OutlinedButton.icon(onPressed: () => _pickDate(true), icon: const Icon(Icons.calendar_today_outlined, size: 17), label: Text(_label(_from, 'From Date'))),
          OutlinedButton.icon(onPressed: () => _pickDate(false), icon: const Icon(Icons.event_outlined, size: 17), label: Text(_label(_to, 'To Date'))),
          FilledButton.icon(onPressed: () {
            if (_from != null && _to != null && _from!.isAfter(_to!)) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('From Date must be before To Date')));
              return;
            }
            FinancialFilters.apply(_siteId, _from, _to);
          }, icon: const Icon(Icons.filter_alt_outlined), label: const Text('Apply Filter')),
          TextButton.icon(onPressed: () => FinancialFilters.apply(null, null, null), icon: Icon(Icons.restart_alt, color: primary), label: const Text('Reset Filter')),
        ]),
      ),
    );
  }
}
