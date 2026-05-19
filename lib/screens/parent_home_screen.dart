// screens/parent_home_screen.dart
//
// ── FIX APPLIED ──────────────────────────────────────────────────────────────
// The unread-message badge was driven by a Timer.periodic (every 2 s) that
// called LocalDB.getUnreadCount() — which reads SharedPreferences, not
// Firestore. Because chat is stored in Firestore (FirebaseService), the local
// SharedPreferences copy is never updated on the receiving device, so the
// badge always showed 0 on real phones.
//
// Fix: replaced _unreadTimer + _pollUnread() with a FirebaseService
// .unreadCountStream() StreamSubscription. The stream fires instantly whenever
// a new unread message arrives in Firestore, giving a true real-time badge
// on every physical device without any polling.
//
// Also fixed: .then((_) => _pollUnread(...)) after Navigator.push was the
// old poll-refresh pattern. It now calls setState to trigger a rebuild, which
// is sufficient because the stream is already live.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../models/models.dart';
import '../widgets/shared_widgets.dart';
import '../services/firebase_service.dart';   // FIX: needed for stream
import 'auth_screens.dart';
import 'child_screens.dart';
import 'shared_chat_screen.dart';

class ParentHomeScreen extends StatefulWidget {
  final String parentEmail, parentName;
  const ParentHomeScreen(
      {super.key, required this.parentEmail, required this.parentName});
  @override
  State<ParentHomeScreen> createState() => _ParentHomeScreenState();
}

class _ParentHomeScreenState extends State<ParentHomeScreen> {
  List<Child> _children = [];
  List<Map<String, dynamic>> _allDoctors = [];
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _pinCode;
  bool _drawerOpen = false;
  String? _acceptedDoctorEmail;
  String? _acceptedDoctorName;
  int _unreadCount = 0;

  // FIX: stream subscription replaces the Timer
  StreamSubscription<int>? _unreadSub;
  // FIX: live doctor↔parent link from Firestore (shared across devices)
  StreamSubscription<Map<String, String>?>? _linkSub;

  List<Map<String, dynamic>> get _filtered => _searchQuery.isEmpty
      ? []
      : _allDoctors
          .where((d) => d['name']
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()))
          .toList();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _unreadSub?.cancel();    // FIX: cancel stream, not a timer
    _linkSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final children = await LocalDB.getChildren(widget.parentEmail);
    final doctors = await LocalDB.getAllDoctors();
    // FIX: load the persisted child-mode PIN so it survives app restarts.
    final savedPin = await LocalDB.getChildPin(widget.parentEmail);
    if (!mounted) return;
    setState(() {
      _children = children;
      _allDoctors = doctors;
      _pinCode = savedPin;
    });

    // FIX (root cause of "messages only show on sender's side"):
    // The accepted doctor↔parent link used to be read from this device's
    // SharedPreferences via LocalDB.findDoctorForParent(). That data only
    // existed on the DOCTOR's phone (where the accept happened) and never
    // synced here, so the parent opened a different/empty chat room.
    //
    // Now we subscribe to the SHARED Firestore link. The instant the doctor
    // accepts on their device, this fires here and the parent's chat opens
    // the SAME room id — messages flow both ways like Messenger.
    _linkSub?.cancel();
    _linkSub = FirebaseService
        .doctorForParentStream(widget.parentEmail)
        .listen((link) {
      if (!mounted) return;
      if (link == null) {
        setState(() {
          _acceptedDoctorEmail = null;
          _acceptedDoctorName = null;
        });
        _unreadSub?.cancel();
        return;
      }
      final dEmail = link['doctorEmail'];
      setState(() {
        _acceptedDoctorEmail = dEmail;
        _acceptedDoctorName = 'Dr. ${link['doctorName']}';
      });

      // (Re)subscribe to the live unread badge for this room.
      if (dEmail != null && dEmail.isNotEmpty) {
        _unreadSub?.cancel();
        _unreadSub = FirebaseService
            .unreadCountStream(
                dEmail, widget.parentEmail, widget.parentEmail)
            .listen(
          (count) {
            if (mounted) setState(() => _unreadCount = count);
          },
          onError: (e) =>
              debugPrint('[ParentHome] unread stream error: $e'),
          cancelOnError: false,
        );
      }
    }, onError: (e) {
      debugPrint('[ParentHome] link stream error: $e');
    });
  }

  void _openAddChild() async {
    final child = await Navigator.push<Child>(
        context, MaterialPageRoute(builder: (_) => const AddChildScreen()));
    if (child != null) {
      final updated = [..._children, child];
      await LocalDB.saveChildren(widget.parentEmail, updated);
      setState(() => _children = updated);
    }
  }

  void _openChildMode(Child child) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ChildModeScreen(
              child: child,
              pinCode: _pinCode,
              parentEmail: widget.parentEmail)));

  // FIX: lets the parent delete a child added by mistake.
  Future<void> _removeChild(Child child) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18)),
        title: const Text('Remove child?'),
        content: Text(
            'Remove "${child.name}"? This deletes the child from this account.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final updated =
        await LocalDB.removeChild(widget.parentEmail, child);
    if (!mounted) return;
    setState(() => _children = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${child.name} removed')),
    );
  }

  Future<void> _logout() async {
    await LocalDB.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (r) => false);
  }

  void _requestDoctor(Map<String, dynamic> doctor) async {
    if (_children.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please add a child first.')));
      return;
    }
    Child? selected;
    if (_children.length == 1) {
      selected = _children.first;
    } else {
      selected = await showModalBottomSheet<Child>(
        context: context,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Select child to request for',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ..._children.map((c) => ListTile(
                      leading: Icon(
                          c.gender == 'Male' ? Icons.boy : Icons.girl,
                          color: c.gender == 'Male'
                              ? Colors.blue
                              : Colors.pink),
                      title: Text(c.name),
                      onTap: () => Navigator.pop(context, c),
                    )),
              ]),
        ),
      );
    }
    if (selected == null) return;
    final age = DateTime.now().year - selected.dateOfBirth.year;
    await LocalDB.sendDoctorRequest(
      doctorEmail: doctor['email'],
      childName: selected.name,
      parentName: widget.parentName,
      parentEmail: widget.parentEmail,
      childAge: age,
      gender: selected.gender,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Request sent to Dr. ${doctor['name']}!'),
        backgroundColor: kDoctorPrimary));
    _searchCtrl.clear();
    setState(() => _searchQuery = '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: Stack(children: [
          Column(children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                        onTap: () =>
                            setState(() => _drawerOpen = !_drawerOpen),
                        child: const Icon(Icons.settings,
                            color: kOrange, size: 30)),
                    const Icon(Icons.account_circle,
                        color: kOrange, size: 34),
                  ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: tr('search_doctors'),
                  hintStyle: const TextStyle(color: kHint),
                  prefixIcon: const Icon(Icons.search, color: kHint),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide.none),
                ),
              ),
            ),
            if (_filtered.isNotEmpty) _searchResults(),
            if (_searchQuery.isNotEmpty && _filtered.isEmpty) _noResults(),
            Expanded(child: _body()),
            _bottomBar(),
          ]),
          if (_drawerOpen) ...[
            GestureDetector(
                onTap: () => setState(() => _drawerOpen = false),
                child: Container(color: Colors.black26)),
            _SettingsDrawer(
              onClose: () => setState(() => _drawerOpen = false),
              currentPin: _pinCode,
              onPinChanged: (p) async {
                // FIX: persist the PIN per parent account so it is set ONCE
                // and survives disconnect/reconnect and app restarts.
                await LocalDB.setChildPin(widget.parentEmail, p);
                if (mounted) setState(() => _pinCode = p);
              },
              onLogout: _logout,
              children: _children,
              pinCode: _pinCode,
              onAddChild: _openAddChild,
              parentEmail: widget.parentEmail,
            ),
          ],
        ]),
      ),
    );
  }

  Widget _searchResults() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14)),
        child: Column(
            children: _filtered
                .map((d) => ListTile(
                      leading: const Icon(Icons.medical_services,
                          color: kOrange),
                      title: Text('Dr. ${d['name']}'),
                      subtitle: Text(d['email'],
                          style: const TextStyle(
                              fontSize: 11, color: kHint)),
                      trailing: GestureDetector(
                        onTap: () => _requestDoctor(d),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                              color: kOrange,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Text('Request',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                      onTap: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    ))
                .toList()),
      );

  Widget _noResults() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14)),
        child: const Row(children: [
          Icon(Icons.search_off, color: kHint),
          SizedBox(width: 8),
          Text('No doctors found.',
              style: TextStyle(color: kHint)),
        ]),
      );

  Widget _body() => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ChatCard(
                doctorName: _acceptedDoctorName,
                unread: _unreadCount,
                onTap: _acceptedDoctorEmail == null
                    ? () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Send a request to a doctor first to unlock chat.')));
                      }
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => SharedChatScreen(
                                    doctorEmail: _acceptedDoctorEmail!,
                                    parentEmail: widget.parentEmail,
                                    myEmail: widget.parentEmail,
                                    myName: widget.parentName,
                                    otherName:
                                        _acceptedDoctorName ?? 'Doctor',
                                    childName: _children.isNotEmpty
                                        ? _children.first.name
                                        : '',
                                    isDoctor: false,
                                  )),
                          // FIX: removed .then(_pollUnread) — the stream
                          // already keeps the badge live. A simple setState
                          // is enough to trigger a rebuild on pop.
                        ).then((_) {
                          if (mounted) setState(() {});
                        }),
              ),
              const SizedBox(height: 12),
              ..._children.map((child) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GestureDetector(
                      onTap: () => _openChildMode(child),
                      onLongPress: () => _removeChild(child),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20)),
                        child: Row(children: [
                          Icon(
                              child.gender == 'Male'
                                  ? Icons.boy
                                  : Icons.girl,
                              color: child.gender == 'Male'
                                  ? Colors.blue
                                  : Colors.pink,
                              size: 30),
                          const SizedBox(width: 12),
                          Text(child.name,
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500)),
                          const Spacer(),
                          const Text('Tap to start 🎮',
                              style: TextStyle(
                                  fontSize: 12, color: kHint)),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent, size: 22),
                            tooltip: 'Remove child',
                            onPressed: () => _removeChild(child),
                          ),
                        ]),
                      ),
                    ),
                  )),
              GestureDetector(
                onTap: _openAddChild,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                            color: Color(0xFFDDDDDD),
                            shape: BoxShape.circle),
                        child: const Icon(Icons.add, size: 28)),
                    const SizedBox(height: 8),
                    Text(tr('add_child'),
                        style: const TextStyle(fontSize: 16)),
                  ]),
                ),
              ),
            ]),
      );

  Widget _bottomBar() => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
            color: const Color(0xFFF5C99A),
            borderRadius: BorderRadius.circular(30)),
        child: const Center(
            child: Icon(Icons.person, color: kOrange, size: 28)),
      );
}

// ── Settings drawer ────────────────────────────────────────────────────────────
class _SettingsDrawer extends StatelessWidget {
  final VoidCallback onClose, onLogout, onAddChild;
  final String? currentPin, pinCode;
  final Function(String) onPinChanged;
  final List<Child> children;
  final String parentEmail;

  const _SettingsDrawer({
    required this.onClose,
    required this.currentPin,
    required this.onPinChanged,
    required this.onLogout,
    required this.children,
    required this.pinCode,
    required this.onAddChild,
    required this.parentEmail,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      bottom: 0,
      width: MediaQuery.of(context).size.width * 0.65,
      child: Material(
        color: const Color(0xFFFAD9B0),
        borderRadius: const BorderRadius.only(
            topRight: Radius.circular(24),
            bottomRight: Radius.circular(24)),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    GestureDetector(
                        onTap: onClose,
                        child: const Icon(Icons.chevron_left, size: 28)),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<String>(
                      valueListenable: appLanguage,
                      builder: (_, __, ___) => Text(tr('settings'),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold)),
                    ),
                    const Spacer(),
                    const Icon(Icons.settings, color: kOrange, size: 24),
                  ]),
                  const SizedBox(height: 24),
                  _DrawerItem(
                      title: tr('language'),
                      subtitle: appLanguage.value,
                      icon: Icons.language,
                      onTap: () {
                        onClose();
                        showDialog(
                            context: context,
                            builder: (_) => LangDialog(
                                current: appLanguage.value));
                      }),
                  _DrawerItem(
                      title: currentPin == null
                          ? tr('set_pin')
                          : tr('change_pin'),
                      icon: Icons.lock_outline,
                      onTap: () {
                        onClose();
                        showDialog(
                            context: context,
                            builder: (_) => PinSetDialog(
                                currentPin: currentPin,
                                onPinChanged: onPinChanged));
                      }),
                  _DrawerItem(
                      title: tr('child_mode'),
                      icon: Icons.child_care,
                      onTap: () {
                        onClose();
                        _enterChildMode(context);
                      }),
                  _DrawerItem(
                      title: tr('add_child'),
                      icon: Icons.person_add_outlined,
                      onTap: () {
                        onClose();
                        Future.delayed(
                            const Duration(milliseconds: 200), onAddChild);
                      }),
                  const Spacer(),
                  GestureDetector(
                    onTap: onLogout,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                          color: const Color(0xFFF5C99A),
                          borderRadius: BorderRadius.circular(30)),
                      child: Center(
                          child: Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                            const Icon(Icons.logout,
                                color: kOrange, size: 22),
                            const SizedBox(width: 8),
                            Text(tr('disconnect'),
                                style: const TextStyle(
                                    color: kOrange,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15)),
                          ])),
                    ),
                  ),
                ]),
          ),
        ),
      ),
    );
  }

  void _enterChildMode(BuildContext context) {
    if (children.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('no_child_for_child_mode'))));
      return;
    }
    void goTo(Child c) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ChildModeScreen(
                child: c, pinCode: pinCode, parentEmail: parentEmail)));
    if (children.length == 1) {
      goTo(children.first);
      return;
    }
    showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select child',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ...children.map((c) => ListTile(
                        leading: Icon(
                            c.gender == 'Male'
                                ? Icons.boy
                                : Icons.girl,
                            color: c.gender == 'Male'
                                ? Colors.blue
                                : Colors.pink),
                        title: Text(c.name),
                        onTap: () {
                          Navigator.pop(context);
                          goTo(c);
                        },
                      )),
                ])));
  }
}

class _DrawerItem extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;
  const _DrawerItem(
      {required this.title,
      required this.icon,
      required this.onTap,
      this.subtitle});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Icon(icon, color: kOrange, size: 22),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w500)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style:
                            const TextStyle(fontSize: 12, color: kHint)),
                ])),
            const Icon(Icons.chevron_right, size: 22, color: kHint),
          ]),
        ),
      );
}

// ── Chat card widget ───────────────────────────────────────────────────────────
class _ChatCard extends StatelessWidget {
  final String? doctorName;
  final int unread;
  final VoidCallback onTap;
  const _ChatCard(
      {required this.doctorName,
      required this.unread,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final connected = doctorName != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: connected
              ? kOrange.withOpacity(0.07)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: connected
              ? Border.all(
                  color: kOrange.withOpacity(0.4), width: 1.5)
              : null,
        ),
        child: Row(children: [
          Stack(children: [
            Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: connected
                        ? kOrange
                        : Colors.grey.shade200,
                    shape: BoxShape.circle),
                child: Icon(Icons.chat_bubble_outline,
                    size: 22,
                    color: connected ? Colors.white : kHint)),
            if (unread > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle),
                    child: Center(
                        child: Text('$unread',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)))),
              ),
          ]),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(tr('chat_with_doctor'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  connected
                      ? (unread > 0
                          ? '$unread new message${unread == 1 ? "" : "s"} from $doctorName'
                          : 'Chat with $doctorName')
                      : 'Send a request to a doctor first',
                  style: TextStyle(
                      fontSize: 12,
                      color: connected
                          ? (unread > 0
                              ? Colors.redAccent
                              : kOrange)
                          : kHint),
                ),
              ])),
          Icon(
              connected
                  ? Icons.arrow_forward_ios
                  : Icons.lock_outline,
              size: 16,
              color: connected ? kOrange : kHint),
        ]),
      ),
    );
  }
}
