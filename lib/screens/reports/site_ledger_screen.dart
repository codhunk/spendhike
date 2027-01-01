import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/app_models.dart';
import '../../services/api_service.dart';
import '../../services/ledger_file_saver.dart';
import '../../widgets/financial_filter_bar.dart';

class SiteLedgerScreen extends StatefulWidget {
  const SiteLedgerScreen({super.key, this.initialSiteId});
  final String? initialSiteId;

  @override
  State<SiteLedgerScreen> createState() => _SiteLedgerScreenState();
}

class _SiteLedgerScreenState extends State<SiteLedgerScreen> {
  List<GroupModel> _sites = [];
  String? _siteId;
  DateTime? _from;
  DateTime? _to;
  Future<Map<String, dynamic>>? _ledger;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _siteId = widget.initialSiteId;
    _from = FinancialFilters.from;
    _to = FinancialFilters.to;
    _loadSites();
  }

  Future<void> _loadSites() async {
    final sites = await ApiService.getGroups();
    if (!mounted) return;
    setState(() {
      _sites = sites;
      if (_siteId == null || !sites.any((site) => site.id == _siteId)) _siteId = sites.isEmpty ? null : sites.first.id;
      _refresh();
    });
  }

  void _refresh() {
    if (_siteId != null) _ledger = ApiService.getSiteLedger(_siteId!, from: _from, to: _to);
  }

  Future<void> _pickDate(bool start) async {
    final date = await showDatePicker(context: context, initialDate: (start ? _from : _to) ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (date != null && mounted) setState(() { if (start) { _from = date; } else { _to = date; } });
  }

  String _date(DateTime? value, String fallback) => value == null ? fallback : value.toIso8601String().substring(0, 10);
  String _money(dynamic value) => '₹${((value as num?) ?? 0).toStringAsFixed(2)}';
  void _notice(String text) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text))); }

  Future<void> _download() async {
    if (_siteId == null || _busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await ApiService.downloadSiteLedgerPdf(_siteId!, from: _from, to: _to);
      final path = await saveLedgerPdf(bytes, 'SpendHike_Site_Ledger.pdf');
      _notice('PDF saved: $path');
    } catch (e) { _notice('PDF download failed: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _share(bool whatsapp) async {
    if (_siteId == null || _busy) return;
    final controller = TextEditingController();
    final recipient = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(whatsapp ? 'Share via WhatsApp' : 'Share via Email'),
      content: TextField(controller: controller, keyboardType: whatsapp ? TextInputType.phone : TextInputType.emailAddress,
        decoration: InputDecoration(labelText: whatsapp ? 'Mobile with country code' : 'Recipient emails', hintText: whatsapp ? '+919876543210' : 'name@example.com, second@example.com')),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Share'))],
    ));
    controller.dispose();
    if (recipient == null || recipient.isEmpty || !mounted) return;
    setState(() => _busy = true);
    _notice(whatsapp ? 'Preparing secure PDF link...' : 'Sending PDF by email...');
    try {
      if (whatsapp) {
        final uri = await ApiService.createWhatsAppLedgerLink(_siteId!, recipient, from: _from, to: _to);
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) throw Exception('Could not open WhatsApp');
        _notice('WhatsApp opened with a 10 minute PDF link. Send the message to share it.');
      } else {
        await ApiService.emailSiteLedger(_siteId!, recipient, from: _from, to: _to);
        _notice('Ledger PDF emailed successfully');
      }
    } catch (e) { _notice('Sharing failed: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Site Ledger')),
    body: SingleChildScrollView(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 230, child: DropdownButtonFormField<String>(
            key: ValueKey(_siteId),
            isExpanded: true,
            value: _sites.any((site) => site.id == _siteId) ? _siteId : null,
            decoration: const InputDecoration(labelText: 'Site Name', border: OutlineInputBorder()),
            items: _sites.map((site) => DropdownMenuItem(value: site.id, child: Text(site.name, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (value) => setState(() { _siteId = value; _refresh(); }),
          )),
          OutlinedButton(onPressed: () => _pickDate(true), child: Text('From: ${_date(_from, 'Beginning')}')),
          OutlinedButton(onPressed: () => _pickDate(false), child: Text('To: ${_date(_to, 'Latest')}')),
          FilledButton(onPressed: () {
            if (_from != null && _to != null && _from!.isAfter(_to!)) { _notice('From date must be before To date'); return; }
            setState(_refresh);
          }, child: const Text('Apply Filter')),
          TextButton(onPressed: () => setState(() { _from = null; _to = null; _refresh(); }), child: const Text('Reset Filter')),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: _busy || _siteId == null ? null : _download, icon: const Icon(Icons.picture_as_pdf), label: const Text('Download PDF')),
          OutlinedButton.icon(onPressed: _busy || _siteId == null ? null : () => _share(false), icon: const Icon(Icons.email_outlined), label: const Text('Share via Email')),
          OutlinedButton.icon(onPressed: _busy || _siteId == null ? null : () => _share(true), icon: const Icon(Icons.chat_outlined), label: const Text('Share via WhatsApp')),
        ]),
        if (_busy) const LinearProgressIndicator(),
        const SizedBox(height: 20),
        if (_ledger == null) const Center(child: Text('No accessible sites found')) else FutureBuilder<Map<String, dynamic>>(
          future: _ledger,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Text('Could not load ledger: ${snapshot.error}');
            final ledger = snapshot.data!;
            final rows = (ledger['entries'] as List).cast<Map<String, dynamic>>();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${(ledger['site'] as Map)['name']} · ${ledger['fromDate'] ?? 'Beginning'} to ${ledger['toDate'] ?? 'Latest'}', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 8, children: [
                _total('Opening', ledger['openingBalance']), _total('Total Debit', ledger['totalDebit']),
                _total('Total Credit', ledger['totalCredit']), _total('Closing', ledger['closingBalance']),
              ]),
              const SizedBox(height: 12),
              if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('No transactions in this date range.')),
              if (rows.isNotEmpty) SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
                columns: const [DataColumn(label: Text('Date')), DataColumn(label: Text('Description')), DataColumn(label: Text('Category')),
                  DataColumn(label: Text('Debit')), DataColumn(label: Text('Credit')), DataColumn(label: Text('Balance'))],
                rows: rows.map((row) => DataRow(cells: [
                  DataCell(Text((row['date'] as String).substring(0, 10))), DataCell(SizedBox(width: 230, child: Text(row['description'].toString(), overflow: TextOverflow.ellipsis))),
                  DataCell(Text(row['category'].toString())), DataCell(Text(_money(row['debit']))),
                  DataCell(Text(_money(row['credit']))), DataCell(Text(_money(row['balance']))),
                ])).toList(),
              )),
            ]);
          },
        ),
      ])),
    ))),
  );

  Widget _total(String label, dynamic value) => Card(child: Padding(
    padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Text(_money(value), style: Theme.of(context).textTheme.titleMedium),
    ]),
  ));
}
