import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../models/models.dart';
import '../services/firebase_service.dart';  // FIX: for live unread streams
import 'auth_screens.dart';
import 'shared_chat_screen.dart';

class DoctorHomeScreen extends StatefulWidget {
  final String userName, doctorEmail;
  const DoctorHomeScreen({super.key, required this.userName, required this.doctorEmail});
  @override
  State<DoctorHomeScreen> createState() => _DoctorHomeScreenState();
}

class _DoctorHomeScreenState extends State<DoctorHomeScreen> {
  int _tab = 0;
  List<PatientRequest> _pending = [], _accepted = [];
  List<DoctorSession> _sessions = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _loadData(); }

  Future<void> _loadData() async {
    final pending  = await LocalDB.getPendingRequests(widget.doctorEmail);
    final accepted = await LocalDB.getAcceptedPatients(widget.doctorEmail);
    final sessions = await LocalDB.getDoctorSessions(widget.doctorEmail);
    if (!mounted) return;
    setState(() {
      _pending  = pending;
      _accepted = accepted;
      _sessions = sessions;
      _loading  = false;
    });
  }

  Future<void> _acceptRequest(PatientRequest req) async {
    await LocalDB.acceptRequest(
        doctorEmail: widget.doctorEmail, requestId: req.id);

    // FIX: persist the doctor↔parent link in Firestore (SHARED across devices).
    // Without this the parent's phone never learns who accepted them, so the
    // two devices open different chat rooms and messages never cross.
    await FirebaseService.linkDoctorParent(
      doctorEmail: widget.doctorEmail,
      parentEmail: req.parentEmail,
      doctorName: widget.userName,
      parentName: req.parentName,
      childName: req.childName,
    );

    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${req.childName} accepted!'),
        backgroundColor: kDoctorPrimary));
  }

  Future<void> _declineRequest(PatientRequest req) async {
    await LocalDB.declineRequest(req.id);
    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Request from ${req.parentName} declined.'), backgroundColor: Colors.redAccent));
  }

  Future<void> _logout() async {
    await LocalDB.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
  }

  Future<void> _onSessionAdded(DoctorSession session) async {
    await LocalDB.saveDoctorSession(doctorEmail: widget.doctorEmail, session: session);
    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Appointment with ${session.patientName} saved!'),
        backgroundColor: kDoctorPrimary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F8FA),
      body: SafeArea(child: Column(children: [
        _topBar(),
        const SizedBox(height: 16),
        _tabRow(),
        const SizedBox(height: 12),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(color: kDoctorPrimary))
            : IndexedStack(index: _tab, children: [
                _PatientsTab(patients: _accepted),
                _MessagesTab(doctorEmail: widget.doctorEmail, patients: _accepted),
                _ScheduleTab(
                  sessions: _sessions,
                  patients: _accepted,
                  onSessionAdded: _onSessionAdded,
                ),
              ])),
      ])),
    );
  }

  Widget _topBar() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    decoration: const BoxDecoration(color: kDoctorPrimary,
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(24), bottomRight: Radius.circular(24))),
    child: Row(children: [
      const CircleAvatar(backgroundColor: Colors.white, radius: 22,
          child: Icon(Icons.medical_services, color: kDoctorPrimary, size: 24)),
      const SizedBox(width: 12),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Welcome back,', style: TextStyle(color: Colors.white70, fontSize: 13)),
        Text('Dr. ${widget.userName}', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
      ]),
      const Spacer(),
      Stack(children: [
        IconButton(icon: const Icon(Icons.notifications_outlined, color: Colors.white, size: 28),
            onPressed: _showNotifications),
        if (_pending.isNotEmpty) Positioned(right: 8, top: 8,
          child: Container(width: 16, height: 16,
              decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
              child: Center(child: Text('${_pending.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))))),
      ]),
      IconButton(icon: const Icon(Icons.logout, color: Colors.white, size: 24), onPressed: _logout),
    ]),
  );

  Widget _tabRow() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        _tabBtn(0, Icons.people_outline,         'Patients'),
        _tabBtn(1, Icons.chat_bubble_outline,    'Messages'),
        _tabBtn(2, Icons.calendar_month_outlined, 'Schedule'),
      ]),
    ),
  );

  Widget _tabBtn(int idx, IconData icon, String label) {
    final sel = _tab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = idx),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
              color: sel ? kDoctorPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Icon(icon, color: sel ? Colors.white : kHint, size: 22),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: sel ? Colors.white : kHint,
                fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  void _showNotifications() {
    showModalBottomSheet(
      context: context, isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.5, minChildSize: 0.3, maxChildSize: 0.9, expand: false,
        builder: (ctx, scroll) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Icon(Icons.notifications, color: kDoctorPrimary),
              const SizedBox(width: 8),
              const Text('Pending Requests', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(20)),
                child: Text('${_pending.length}', style: const TextStyle(color: kDoctorPrimary, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 16),
            if (_pending.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24),
                  child: Text('No pending requests 🎉', style: TextStyle(color: kHint, fontSize: 15))))
            else
              Expanded(child: ListView(controller: scroll, children: _pending.map((req) =>
                  _RequestCard(req: req,
                    onAccept: () { Navigator.pop(context); _acceptRequest(req); },
                    onDecline: () { Navigator.pop(context); _declineRequest(req); },
                  )).toList())),
          ]),
        ),
      ),
    );
  }
}

// ── Request card ──────────────────────────
class _RequestCard extends StatelessWidget {
  final PatientRequest req;
  final VoidCallback onAccept, onDecline;
  const _RequestCard({required this.req, required this.onAccept, required this.onDecline});

  @override
  Widget build(BuildContext context) {
    final isBoy = req.gender == 'Male';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kDoctorPrimary.withOpacity(0.2))),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: isBoy ? const Color(0xFFBBDEFB) : const Color(0xFFF8BBD0),
          radius: 22,
          child: Text(isBoy ? '👦' : '👧', style: const TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(req.childName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          Text('Parent: ${req.parentName}', style: const TextStyle(color: kHint, fontSize: 12)),
          Text('Age: ${req.childAge} years', style: const TextStyle(color: kHint, fontSize: 12)),
        ])),
        Column(children: [
          _actionBtn('Accept', kDoctorPrimary, Colors.white, onAccept),
          const SizedBox(height: 6),
          _actionBtn('Decline', Colors.transparent, Colors.redAccent, onDecline,
              border: Border.all(color: Colors.redAccent)),
        ]),
      ]),
    );
  }

  Widget _actionBtn(String label, Color bg, Color fg, VoidCallback onTap, {Border? border}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: border),
          child: Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      );
}

// ── Patients tab ──────────────────────────
class _PatientsTab extends StatelessWidget {
  final List<PatientRequest> patients;
  const _PatientsTab({required this.patients});

  @override
  Widget build(BuildContext context) {
    if (patients.isEmpty) {
      return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('🏥', style: TextStyle(fontSize: 56)), SizedBox(height: 16),
        Text('No patients yet.', style: TextStyle(color: kDoctorPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        Text('Accept requests from the notifications bell.', textAlign: TextAlign.center,
            style: TextStyle(color: kHint, fontSize: 14)),
      ]));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${patients.length} Active Patient${patients.length != 1 ? 's' : ''}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.88),
          itemCount: patients.length,
          itemBuilder: (_, i) => _PatientCard(patient: patients[i]),
        ),
      ]),
    );
  }
}

class _PatientCard extends StatelessWidget {
  final PatientRequest patient;
  const _PatientCard({required this.patient});

  @override
  Widget build(BuildContext context) {
    final isBoy = patient.gender == 'Male';
    final color = isBoy ? const Color(0xFFBBDEFB) : const Color(0xFFF8BBD0);
    final darkColor = isBoy ? kDoctorPrimary : const Color(0xFFAD1457);
    return GestureDetector(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => PatientDashboardScreen(patient: patient))),
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))]),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 64, height: 64,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
              child: Center(child: Text(isBoy ? '👦' : '👧', style: const TextStyle(fontSize: 34)))),
          const SizedBox(height: 10),
          Text(patient.childName, textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          Text(patient.parentName, textAlign: TextAlign.center,
              style: const TextStyle(color: kHint, fontSize: 11)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
            child: Text('Age ${patient.childAge}',
                style: TextStyle(color: darkColor, fontSize: 11, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          const Text('View Dashboard →',
              style: TextStyle(color: kDoctorPrimary, fontSize: 11, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

// ── Patient dashboard ─────────────────────
class PatientDashboardScreen extends StatefulWidget {
  final PatientRequest patient;
  const PatientDashboardScreen({super.key, required this.patient});
  @override
  State<PatientDashboardScreen> createState() => _PatientDashboardScreenState();
}

class _PatientDashboardScreenState extends State<PatientDashboardScreen> {
  Map<String, double>? _scores;
  int _sessionCount = 0;
  bool _loading = true;

  static const Map<String, Color> _catColors = {
    'Social': Color(0xFF4D96FF), 'Language': Color(0xFF6BCB77),
    'Repetitive': Color(0xFFFF6B6B), 'Emotional': Color(0xFFFFD93D),
    'Sensory': Color(0xFFBB6BD9),
  };

  @override
  void initState() { super.initState(); _loadScores(); }

  Future<void> _loadScores() async {
    final scores = await LocalDB.getChildScores(
        childName: widget.patient.childName, parentEmail: widget.patient.parentEmail);
    final count  = await LocalDB.getSessionCount(
        childName: widget.patient.childName, parentEmail: widget.patient.parentEmail);
    if (!mounted) return;
    setState(() { _scores = scores; _sessionCount = count; _loading = false; });
  }

  String _level(double s) => s < 1.0 ? 'Low' : s < 2.0 ? 'Moderate' : s < 2.7 ? 'Elevated' : 'High';
  Color  _levelColor(double s) => s < 1.0 ? Colors.green : s < 2.0 ? const Color(0xFF4D96FF) : s < 2.7 ? kOrange : Colors.redAccent;

  @override
  Widget build(BuildContext context) {
    final isBoy = widget.patient.gender == 'Male';
    return Scaffold(
      backgroundColor: const Color(0xFFF0F8FA),
      appBar: AppBar(backgroundColor: kDoctorPrimary, foregroundColor: Colors.white,
          title: Text(widget.patient.childName), elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kDoctorPrimary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _profileCard(isBoy),
                const SizedBox(height: 24),
                if (_scores == null) _noDataCard()
                else ...[
                  const Text('Category Scores',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
                  const SizedBox(height: 4),
                  const Text('Based on latest questionnaire (0 = Never, 3 = Always)',
                      style: TextStyle(fontSize: 12, color: kHint)),
                  const SizedBox(height: 16),
                  _scoresCard(),
                  const SizedBox(height: 24),
                  _summaryNote(),
                ],
                const SizedBox(height: 20),
              ]),
            ),
    );
  }

  Widget _profileCard(bool isBoy) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12)]),
    child: Row(children: [
      Container(width: 70, height: 70,
          decoration: BoxDecoration(
              color: isBoy ? const Color(0xFFBBDEFB) : const Color(0xFFF8BBD0),
              borderRadius: BorderRadius.circular(18)),
          child: Center(child: Text(isBoy ? '👦' : '👧', style: const TextStyle(fontSize: 38)))),
      const SizedBox(width: 16),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.patient.childName,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        Text('Parent: ${widget.patient.parentName}', style: const TextStyle(color: kHint, fontSize: 13)),
        Text('Age: ${widget.patient.childAge} years old', style: const TextStyle(color: kHint, fontSize: 13)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(20)),
          child: Text('$_sessionCount session${_sessionCount != 1 ? 's' : ''} completed',
              style: const TextStyle(color: kDoctorPrimary, fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      ])),
    ]),
  );

  Widget _noDataCard() => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: const Column(children: [
      Text('📋', style: TextStyle(fontSize: 48)), SizedBox(height: 12),
      Text('No questionnaire data yet',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
      SizedBox(height: 8),
      Text('Scores will appear here once the child completes the questionnaire.',
          textAlign: TextAlign.center, style: TextStyle(color: kHint, fontSize: 13)),
    ]),
  );

  Widget _scoresCard() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12)]),
    child: Column(children: _scores!.entries.map((e) {
      final pct = e.value / 3.0;
      final color = _catColors[e.key] ?? kOrange;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              Container(width: 10, height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: _levelColor(e.value).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10)),
              child: Text(_level(e.value),
                  style: TextStyle(color: _levelColor(e.value), fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 6),
          Stack(children: [
            Container(height: 10,
                decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10))),
            FractionallySizedBox(widthFactor: pct,
              child: Container(height: 10,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)))),
          ]),
          const SizedBox(height: 3),
          Text('Score: ${e.value.toStringAsFixed(1)} / 3.0',
              style: const TextStyle(fontSize: 11, color: kHint)),
        ]),
      );
    }).toList()),
  );

  Widget _summaryNote() {
    final high = _scores!.entries.where((e) => e.value >= 2.0).map((e) => e.key).toList();
    final msg = high.isEmpty
        ? 'All categories show low levels. Keep monitoring.'
        : 'Elevated scores in: ${high.join(', ')}. Further evaluation may be recommended.';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kDoctorPrimary.withOpacity(0.3))),
      child: Row(children: [
        const Icon(Icons.info_outline, color: kDoctorPrimary),
        const SizedBox(width: 10),
        Expanded(child: Text(msg, style: const TextStyle(color: kDoctorPrimary, fontSize: 13, height: 1.5))),
      ]),
    );
  }
}

// ── Messages tab ──────────────────────────
// ── Messages tab (live unread counts via Firestore streams) ──────────────────
//
// FIX: replaced Timer.periodic + LocalDB.getUnreadCount() (SharedPreferences)
// with one FirebaseService.unreadCountStream() per patient.
//
// The old poll read from SharedPreferences which is local to each device —
// messages sent from a doctor's phone never appeared in the parent's
// SharedPreferences, so the unread count was permanently 0 on real devices.
// Firestore streams push the correct count to every connected device instantly.
class _MessagesTab extends StatefulWidget {
  final String doctorEmail;
  final List<PatientRequest> patients;
  const _MessagesTab({required this.doctorEmail, required this.patients});
  @override State<_MessagesTab> createState() => _MessagesTabState();
}
class _MessagesTabState extends State<_MessagesTab> {
  final Map<String, int> _unread = {};
  // FIX: one StreamSubscription per patient instead of a single timer
  final Map<String, StreamSubscription<int>> _subs = {};

  @override
  void initState() {
    super.initState();
    _subscribeAll();
  }

  void _subscribeAll() {
    for (final p in widget.patients) {
      _subs[p.parentEmail]?.cancel();
      _subs[p.parentEmail] = FirebaseService
          .unreadCountStream(
              widget.doctorEmail, p.parentEmail, widget.doctorEmail)
          .listen(
            (count) {
              if (mounted) setState(() => _unread[p.parentEmail] = count);
            },
            onError: (e) {
              debugPrint('[MessagesTab] unread stream error for '
                  '${p.parentEmail}: $e');
            },
            cancelOnError: false,
          );
    }
  }

  @override
  void didUpdateWidget(_MessagesTab old) {
    super.didUpdateWidget(old);
    // Re-subscribe if the patient list changed (e.g. new patient accepted)
    if (old.patients != widget.patients) {
      for (final sub in _subs.values) sub.cancel();
      _subs.clear();
      _subscribeAll();
    }
  }

  @override
  void dispose() {
    for (final sub in _subs.values) sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.patients.isEmpty) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('💬', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text('No patients yet.', style: TextStyle(color: kDoctorPrimary, fontSize: 17, fontWeight: FontWeight.bold)),
          SizedBox(height: 6),
          Text('Accept a request to start messaging.', textAlign: TextAlign.center, style: TextStyle(color: kHint, fontSize: 14)),
        ]),
      ));
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: widget.patients.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final p = widget.patients[i];
        final isBoy   = p.gender == 'Male';
        final unread  = _unread[p.parentEmail] ?? 0;
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: Container(width: 48, height: 48,
              decoration: BoxDecoration(
                  color: isBoy ? const Color(0xFFBBDEFB) : const Color(0xFFF8BBD0),
                  borderRadius: BorderRadius.circular(14)),
              child: Center(child: Text(isBoy ? '👦' : '👧',
                  style: const TextStyle(fontSize: 26)))),
          title: Text(p.parentName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          subtitle: Text('Re: ${p.childName}',
              style: const TextStyle(color: kHint, fontSize: 12)),
          trailing: unread > 0
              ? Container(
                  width: 26, height: 26,
                  decoration: const BoxDecoration(
                      color: Colors.redAccent, shape: BoxShape.circle),
                  child: Center(child: Text('$unread',
                      style: const TextStyle(color: Colors.white,
                          fontSize: 12, fontWeight: FontWeight.bold))))
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: kDoctorLight,
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('Chat', style: TextStyle(
                      color: kDoctorPrimary, fontSize: 11,
                      fontWeight: FontWeight.w600))),
          onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => SharedChatScreen(
                doctorEmail: widget.doctorEmail,
                parentEmail: p.parentEmail,
                myEmail:     widget.doctorEmail,
                myName:      'Doctor',
                otherName:   p.parentName,
                childName:   p.childName,
                isDoctor:    true,
              // FIX: removed .then((_) => _poll()) — streams are live,
              // a setState rebuild is sufficient.
              ))).then((_) { if (mounted) setState(() {}); }),
        );
      },
    );
  }
}


// ── Schedule tab ──────────────────────────
class _ScheduleTab extends StatefulWidget {
  final List<DoctorSession> sessions;
  final List<PatientRequest> patients;
  final Future<void> Function(DoctorSession) onSessionAdded;

  const _ScheduleTab({
    required this.sessions,
    required this.patients,
    required this.onSessionAdded,
  });

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<_ScheduleTab> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  static const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  String _monthName(int m) => _months[m - 1];

  bool _hasSession(DateTime day) => widget.sessions.any((s) =>
      s.dateTime.year == day.year && s.dateTime.month == day.month && s.dateTime.day == day.day);

  List<DoctorSession> _sessionsFor(DateTime day) => widget.sessions
      .where((s) => s.dateTime.year == day.year && s.dateTime.month == day.month && s.dateTime.day == day.day).toList();

  List<DoctorSession> get _upcoming {
    final now = DateTime.now();
    return widget.sessions.where((s) => s.dateTime.isAfter(now)).toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      SingleChildScrollView(
        padding: const EdgeInsets.only(left: 16, right: 16, bottom: 100),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _calendarCard(),
          const SizedBox(height: 20),
          if (_selectedDay != null) ...[
            Text('Sessions on ${_selectedDay!.day} ${_monthName(_selectedDay!.month)}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
            const SizedBox(height: 8),
            ..._sessionsFor(_selectedDay!).map((s) => _SessionTile(session: s)),
            if (_sessionsFor(_selectedDay!).isEmpty)
              _emptyCard(Icons.event_available, 'No sessions scheduled for this day.'),
            const SizedBox(height: 20),
          ],
          const Text('Upcoming Sessions',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
          const SizedBox(height: 8),
          ..._upcoming.map((s) => _SessionTile(session: s)),
          if (_upcoming.isEmpty) _emptyCard(Icons.calendar_today, 'No upcoming sessions.'),
          const SizedBox(height: 20),
        ]),
      ),
      Positioned(
        bottom: 20, right: 20,
        child: FloatingActionButton.extended(
          backgroundColor: kDoctorPrimary,
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text('New Appointment', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          onPressed: () => _showAddSheet(context),
        ),
      ),
    ]);
  }

  Widget _emptyCard(IconData icon, String text) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [Icon(icon, color: kHint), const SizedBox(width: 10), Text(text, style: const TextStyle(color: kHint))]),
  );

  Widget _calendarCard() => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12)]),
    padding: const EdgeInsets.all(16),
    child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(icon: const Icon(Icons.chevron_left, color: kDoctorPrimary),
            onPressed: () => setState(() => _focusedDay = DateTime(_focusedDay.year, _focusedDay.month - 1))),
        Text('${_monthName(_focusedDay.month)} ${_focusedDay.year}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kDoctorPrimary)),
        IconButton(icon: const Icon(Icons.chevron_right, color: kDoctorPrimary),
            onPressed: () => setState(() => _focusedDay = DateTime(_focusedDay.year, _focusedDay.month + 1))),
      ]),
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: ['Mo','Tu','We','Th','Fr','Sa','Su'].map((d) =>
              SizedBox(width: 36, child: Center(child: Text(d,
                  style: const TextStyle(color: kHint, fontSize: 12, fontWeight: FontWeight.w600))))).toList()),
      const SizedBox(height: 8),
      _buildGrid(),
    ]),
  );

  Widget _buildGrid() {
    final firstDay = DateTime(_focusedDay.year, _focusedDay.month, 1);
    final startWeekday = firstDay.weekday;
    final daysInMonth = DateUtils.getDaysInMonth(_focusedDay.year, _focusedDay.month);
    final rows = ((startWeekday - 1 + daysInMonth) / 7).ceil();

    return GridView.builder(
      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7, childAspectRatio: 1.0, mainAxisSpacing: 4),
      itemCount: rows * 7,
      itemBuilder: (_, index) {
        final dayNum = index - (startWeekday - 2);
        if (dayNum < 1 || dayNum > daysInMonth) return const SizedBox();
        final day = DateTime(_focusedDay.year, _focusedDay.month, dayNum);
        final isToday    = DateUtils.isSameDay(day, DateTime.now());
        final isSelected = _selectedDay != null && DateUtils.isSameDay(day, _selectedDay!);
        final hasSess    = _hasSession(day);
        return GestureDetector(
          onTap: () => setState(() => _selectedDay = day),
          child: Container(
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              color: isSelected ? kDoctorPrimary : isToday ? kDoctorLight : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Stack(alignment: Alignment.center, children: [
              Text('$dayNum', style: TextStyle(fontSize: 13,
                  fontWeight: isToday || isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.white : isToday ? kDoctorPrimary : Colors.black87)),
              if (hasSess && !isSelected)
                Positioned(bottom: 3, child: Container(width: 5, height: 5,
                    decoration: const BoxDecoration(color: kOrange, shape: BoxShape.circle))),
            ]),
          ),
        );
      },
    );
  }

  void _showAddSheet(BuildContext context) {
    if (widget.patients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Accept patients first before scheduling.')),
      );
      return;
    }

    PatientRequest selected = widget.patients.first;
    DateTime pickedDate     = DateTime.now().add(const Duration(days: 1));
    TimeOfDay pickedTime    = const TimeOfDay(hour: 10, minute: 0);
    final notesCtrl         = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
            left: 20, right: 20, top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Header
            Row(children: [
              Container(padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.calendar_month, color: kDoctorPrimary, size: 20)),
              const SizedBox(width: 10),
              const Text('New Appointment',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kDoctorPrimary)),
            ]),
            const SizedBox(height: 20),

            // Patient picker
            const Text('Patient', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kDoctorPrimary)),
            const SizedBox(height: 6),
            DropdownButtonFormField<PatientRequest>(
              value: selected,
              decoration: InputDecoration(
                filled: true, fillColor: kDoctorLight,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              items: widget.patients.map((p) => DropdownMenuItem(
                value: p,
                child: Text('${p.childName}  ·  ${p.parentName}',
                    style: const TextStyle(fontSize: 13)),
              )).toList(),
              onChanged: (p) => setModal(() => selected = p!),
            ),
            const SizedBox(height: 16),

            // Date + Time row
            Row(children: [
              // Date
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Date', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kDoctorPrimary)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: pickedDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      builder: (c, child) => Theme(
                        data: Theme.of(c).copyWith(
                            colorScheme: const ColorScheme.light(primary: kDoctorPrimary)),
                        child: child!,
                      ),
                    );
                    if (d != null) setModal(() => pickedDate = d);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      const Icon(Icons.calendar_today, size: 15, color: kDoctorPrimary),
                      const SizedBox(width: 8),
                      Text('${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                          style: const TextStyle(fontSize: 13)),
                    ]),
                  ),
                ),
              ])),
              const SizedBox(width: 12),
              // Time
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Time', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kDoctorPrimary)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () async {
                    final t = await showTimePicker(
                      context: ctx, initialTime: pickedTime,
                      builder: (c, child) => Theme(
                        data: Theme.of(c).copyWith(
                            colorScheme: const ColorScheme.light(primary: kDoctorPrimary)),
                        child: child!,
                      ),
                    );
                    if (t != null) setModal(() => pickedTime = t);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(color: kDoctorLight, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      const Icon(Icons.access_time, size: 15, color: kDoctorPrimary),
                      const SizedBox(width: 8),
                      Text(pickedTime.format(ctx), style: const TextStyle(fontSize: 13)),
                    ]),
                  ),
                ),
              ])),
            ]),
            const SizedBox(height: 16),

            // Notes
            const Text('Notes', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kDoctorPrimary)),
            const SizedBox(height: 6),
            TextField(
              controller: notesCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'e.g. Follow-up session, first evaluation...',
                hintStyle: const TextStyle(color: kHint, fontSize: 13),
                filled: true, fillColor: kDoctorLight,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kDoctorPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: () async {
                  final dt = DateTime(
                    pickedDate.year, pickedDate.month, pickedDate.day,
                    pickedTime.hour, pickedTime.minute,
                  );
                  final session = DoctorSession(
                    id: 's${DateTime.now().millisecondsSinceEpoch}',
                    patientName: selected.childName,
                    parentName:  selected.parentName,
                    parentEmail: selected.parentEmail,
                    dateTime:    dt,
                    notes: notesCtrl.text.trim().isEmpty ? 'Session' : notesCtrl.text.trim(),
                  );
                  Navigator.pop(ctx);
                  await widget.onSessionAdded(session);
                },
                child: const Text('Save Appointment',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  final DoctorSession session;
  const _SessionTile({required this.session});

  static const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  @override
  Widget build(BuildContext context) {
    final now     = DateTime.now();
    final isToday = DateUtils.isSameDay(session.dateTime, now);
    final isSoon  = session.dateTime.difference(now).inHours < 3 && session.dateTime.isAfter(now);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
          border: isSoon ? Border.all(color: kOrange, width: 1.5) : null,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
      child: Row(children: [
        Container(width: 50, height: 50,
            decoration: BoxDecoration(
                color: isToday ? kDoctorPrimary : kDoctorLight,
                borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${session.dateTime.day}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                  color: isToday ? Colors.white : kDoctorPrimary)),
              Text(_months[session.dateTime.month - 1],
                  style: TextStyle(fontSize: 10, color: isToday ? Colors.white70 : kHint)),
            ])),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(session.patientName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            if (isSoon) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: kOrange.withOpacity(0.15), borderRadius: BorderRadius.circular(6)),
                child: const Text('Soon', style: TextStyle(color: kOrange, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ]),
          Text(session.notes, style: const TextStyle(color: kHint, fontSize: 12)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            '${session.dateTime.hour.toString().padLeft(2, '0')}:${session.dateTime.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kDoctorPrimary),
          ),
          const SizedBox(height: 4),
          const Icon(Icons.videocam_outlined, color: kDoctorAccent, size: 18),
        ]),
      ]),
    );
  }
}
