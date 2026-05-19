// screens/admin_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../models/models.dart';
import 'auth_screens.dart';

// ── Admin palette ─────────────────────────
const Color kAdmin       = Color(0xFF1A237E);
const Color kAdminLight  = Color(0xFFE8EAF6);
const Color kAdminAccent = Color(0xFF3949AB);

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  List<DoctorVerification> _all = [];
  bool _loading = true;

  List<DoctorVerification> get _pending  =>
      _all.where((v) => v.status == 'pending').toList();
  List<DoctorVerification> get _approved =>
      _all.where((v) => v.status == 'approved').toList();
  List<DoctorVerification> get _rejected =>
      _all.where((v) => v.status == 'rejected').toList();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    final list = await LocalDB.getAllVerifications();
    if (!mounted) return;
    setState(() { _all = list; _loading = false; });
  }

  Future<void> _setStatus(DoctorVerification doc, String status) async {
    await LocalDB.setVerificationStatus(email: doc.email, status: status);
    await _load();
    if (!mounted) return;
    final label = status == 'approved' ? 'approved ✅' : 'rejected ❌';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Dr. ${doc.name} $label'),
      backgroundColor: status == 'approved' ? Colors.green : Colors.redAccent,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F3FD),
      body: SafeArea(child: Column(children: [
        // ── Header ──────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          decoration: const BoxDecoration(
            color: kAdmin,
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(28),
              bottomRight: Radius.circular(28)),
          ),
          child: Column(children: [
            Row(children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.admin_panel_settings,
                    color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Admin Panel',
                    style: TextStyle(color: Colors.white, fontSize: 20,
                        fontWeight: FontWeight.bold)),
                Text('Ammel Platform',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
              ]),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.logout, color: Colors.white70),
                tooltip: 'Log out',
                onPressed: () => Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => const LoginScreen())),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              _statChip('${_pending.length}',  'Pending',  kOrange),
              const SizedBox(width: 8),
              _statChip('${_approved.length}', 'Approved', Colors.green),
              const SizedBox(width: 8),
              _statChip('${_rejected.length}', 'Rejected', Colors.redAccent),
            ]),
            const SizedBox(height: 14),
            TabBar(
              controller: _tabs,
              indicator: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10)),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white54,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: 'Pending (${_pending.length})'),
                Tab(text: 'Approved (${_approved.length})'),
                Tab(text: 'Rejected (${_rejected.length})'),
              ],
            ),
          ]),
        ),
        // ── Body ────────────────────────────────────────────────────────
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAdmin))
              : TabBarView(controller: _tabs, children: [
                  _VerifList(docs: _pending,  onAction: _setStatus, showActions: true),
                  _VerifList(docs: _approved, onAction: _setStatus, showActions: false),
                  _VerifList(docs: _rejected, onAction: _setStatus, showActions: false),
                ]),
        ),
      ])),
    );
  }

  Widget _statChip(String count, String label, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Column(children: [
        Text(count, style: const TextStyle(color: Colors.white, fontSize: 20,
            fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
    ),
  );
}

// ── List ──────────────────────────────────
class _VerifList extends StatelessWidget {
  final List<DoctorVerification> docs;
  final Future<void> Function(DoctorVerification, String) onAction;
  final bool showActions;
  const _VerifList(
      {required this.docs, required this.onAction, required this.showActions});

  @override
  Widget build(BuildContext context) {
    if (docs.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.inbox_outlined, size: 64, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Text('Nothing here yet',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 16)),
      ]));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: docs.length,
      itemBuilder: (_, i) => _VerifCard(
          doc: docs[i], onAction: onAction, showActions: showActions),
    );
  }
}

// ── Card ──────────────────────────────────
class _VerifCard extends StatelessWidget {
  final DoctorVerification doc;
  final Future<void> Function(DoctorVerification, String) onAction;
  final bool showActions;
  const _VerifCard(
      {required this.doc, required this.onAction, required this.showActions});

  Color get _statusColor => switch (doc.status) {
    'approved' => Colors.green,
    'rejected' => Colors.redAccent,
    _          => kOrange,
  };

  String get _statusLabel => switch (doc.status) {
    'approved' => '✅ Approved',
    'rejected' => '❌ Rejected',
    _          => '⏳ Pending',
  };

  String _fmt(DateTime? d) {
    if (d == null) return '—';
    return '${d.day}/${d.month}/${d.year}  '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  String _fmtSize(int bytes) {
    if (bytes == 0) return '';
    if (bytes < 1024) return ' · ${bytes}B';
    if (bytes < 1024 * 1024) return ' · ${(bytes / 1024).toStringAsFixed(1)}KB';
    return ' · ${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }

  // Full-screen photo viewer
  void _viewPhoto(BuildContext ctx) {
    Navigator.push(ctx, MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text('Dr. ${doc.name} — Profile Photo',
              style: const TextStyle(color: Colors.white, fontSize: 14)),
        ),
        body: Center(
          child: InteractiveViewer(
            child: Image.memory(base64Decode(doc.photoBytes)),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = doc.photoBytes.isNotEmpty;
    final hasCert  = doc.certFileName.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _statusColor.withOpacity(0.25), width: 1.5),
        boxShadow: [BoxShadow(
            color: Colors.black.withOpacity(0.05), blurRadius: 12)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Header: avatar + name + status ────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: kAdmin.withOpacity(0.04),
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20)),
          ),
          child: Row(children: [
            // Real photo avatar or initial
            GestureDetector(
              onTap: hasPhoto ? () => _viewPhoto(context) : null,
              child: Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: hasPhoto ? Colors.green : kAdminLight, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: hasPhoto
                    ? Image.memory(base64Decode(doc.photoBytes),
                        fit: BoxFit.cover)
                    : Container(
                        color: kAdminLight,
                        child: Center(child: Text(
                          doc.name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(fontSize: 22,
                              fontWeight: FontWeight.bold, color: kAdmin),
                        ))),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text('Dr. ${doc.name}',
                  style: const TextStyle(fontSize: 16,
                      fontWeight: FontWeight.bold, color: kAdmin)),
              Text(doc.email,
                  style: const TextStyle(fontSize: 12, color: kHint)),
              if (hasPhoto)
                const Text('Tap photo to enlarge',
                    style: TextStyle(fontSize: 10, color: kHint,
                        fontStyle: FontStyle.italic)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _statusColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _statusColor.withOpacity(0.4)),
              ),
              child: Text(_statusLabel,
                  style: TextStyle(color: _statusColor, fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          ]),
        ),

        // ── Documents section ──────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('DOCUMENTS',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                    color: kHint, letterSpacing: 0.6)),
            const SizedBox(height: 10),

            // ── Photo row ────────────────────────────────────────────
            _DocRow(
              icon: Icons.image_outlined,
              label: 'Profile Photo',
              value: doc.photoFileName.isNotEmpty
                  ? doc.photoFileName : '—',
              extra: '',
              done: hasPhoto,
              onTap: hasPhoto ? () => _viewPhoto(context) : null,
              trailing: hasPhoto
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(base64Decode(doc.photoBytes),
                          width: 36, height: 36, fit: BoxFit.cover))
                  : null,
            ),
            const SizedBox(height: 8),

            // ── Certificate row ──────────────────────────────────────
            _DocRow(
              icon: Icons.picture_as_pdf_outlined,
              label: 'Medical Certificate',
              value: hasCert ? doc.certFileName : '—',
              extra: hasCert ? _fmtSize(doc.certFileSize) : '',
              done: hasCert,
            ),
            const SizedBox(height: 14),

            // ── Timestamps ───────────────────────────────────────────
            Row(children: [
              Expanded(child: _TimeRow('Submitted', doc.submittedAt)),
              if (doc.reviewedAt != null)
                Expanded(child: _TimeRow('Reviewed', doc.reviewedAt)),
            ]),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // ── Action buttons ───────────────────────────────────────
            if (showActions)
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: () => onAction(doc, 'rejected'),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Reject',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent, width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton.icon(
                  onPressed: () => onAction(doc, 'approved'),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Approve',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                )),
              ])
            else
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (doc.status == 'approved')
                  TextButton.icon(
                    onPressed: () => onAction(doc, 'rejected'),
                    icon: const Icon(Icons.undo, size: 16),
                    label: const Text('Revoke',
                        style: TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent),
                  ),
                if (doc.status == 'rejected')
                  TextButton.icon(
                    onPressed: () => onAction(doc, 'approved'),
                    icon: const Icon(Icons.undo, size: 16),
                    label: const Text('Re-approve',
                        style: TextStyle(fontSize: 12)),
                    style: TextButton.styleFrom(foregroundColor: Colors.green),
                  ),
              ]),
          ]),
        ),
      ]),
    );
  }
}

// ── Doc row widget ────────────────────────
class _DocRow extends StatelessWidget {
  final IconData icon;
  final String label, value, extra;
  final bool done;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _DocRow({
    required this.icon, required this.label, required this.value,
    required this.extra, required this.done,
    this.onTap, this.trailing,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: done ? Colors.green.withOpacity(0.05) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: done ? Colors.green.withOpacity(0.3) : Colors.grey.shade200),
      ),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
              color: done
                  ? Colors.green.withOpacity(0.1) : kAdminLight,
              borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: done ? Colors.green : kAdmin, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text(label, style: const TextStyle(fontSize: 11, color: kHint)),
          Text('$value$extra',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
        ])),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        const SizedBox(width: 6),
        Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
            color: done ? Colors.green : Colors.grey.shade300, size: 18),
      ]),
    ),
  );
}

// ── Time row widget ───────────────────────
class _TimeRow extends StatelessWidget {
  final String label;
  final DateTime? dt;
  const _TimeRow(this.label, this.dt);

  String _fmt(DateTime? d) {
    if (d == null) return '—';
    return '${d.day}/${d.month}/${d.year}  '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Row(children: [
    const Icon(Icons.access_time, size: 13, color: kHint),
    const SizedBox(width: 4),
    Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
      Text(label, style: const TextStyle(fontSize: 10, color: kHint)),
      Text(_fmt(dt),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
    ])),
  ]);
}
