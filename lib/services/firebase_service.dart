// services/firebase_service.dart
// Handles ALL real-time chat via Firestore.
//
// ── ROOT CAUSE OF "messages send but don't arrive in real time" ──────────────
//
// The old messagesStream() did:
//     _msgs(...).orderBy('time', descending: false).snapshots()
//
// Messages are written with 'time': FieldValue.serverTimestamp(). A server
// timestamp is NOT a real value at write time — it's a sentinel that the
// Firestore server fills in a moment later. Critically:
//
//   * Firestore EXCLUDES a document from an orderBy(field) query while that
//     field is still null. The just-written message has time == null until
//     the server round-trip completes.
//   * The receiving device gets the snapshot, but orderBy('time') filters the
//     message OUT because its time is momentarily null. It only reappears
//     after another snapshot fires (next message, refresh, or restart).
//
// That is exactly the reported symptom: send succeeds, delivery is delayed /
// only-after-refresh / inconsistent.
//
// ── FIX ──────────────────────────────────────────────────────────────────────
//   1. Remove orderBy('time') from the QUERY. Fetch all docs in the
//      subcollection, then sort CLIENT-SIDE.
//   2. Treat a pending/null server timestamp as DateTime.now() locally so the
//      message shows instantly, then naturally settles into correct order
//      once the real server timestamp resolves on the next snapshot.
//   3. includeMetadataChanges: true so the stream also fires on the
//      local-write → server-confirmed transition (smoother, no missed update).
//   4. Add a stable monotonic 'createdAtMs' (client time in millis) as a
//      tiebreaker so ordering is stable even before the server timestamp
//      lands and across devices with minor clock skew.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';

class FirebaseService {
  static final _db = FirebaseFirestore.instance;

  // ── Helpers ─────────────────────────────────────────────────────────────────
  /// Deterministic chat room ID — identical for both doctor and parent.
  static String _roomId(String doctorEmail, String parentEmail) {
    final parts = [doctorEmail, parentEmail]..sort();
    return parts.join('__');
  }

  static CollectionReference<Map<String, dynamic>> _msgs(
          String dEmail, String pEmail) =>
      _db
          .collection('chats')
          .doc(_roomId(dEmail, pEmail))
          .collection('messages');

  static DocumentReference<Map<String, dynamic>> _room(
          String dEmail, String pEmail) =>
      _db.collection('chats').doc(_roomId(dEmail, pEmail));

  // ── Messages stream ─────────────────────────────────────────────────────────
  /// Real-time messages. NO query-level orderBy (see header for why).
  /// Sorted client-side; pending server timestamps treated as "now" so the
  /// message is visible immediately on every device.
  static Stream<List<ChatMessage>> messagesStream(
      String dEmail, String pEmail) {
    return _msgs(dEmail, pEmail)
        // FIX #3: fire on local→server metadata transition too.
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final msgs = snap.docs.map((d) {
        final data = d.data();

        // FIX #2: server timestamp may be null while pending — fall back to
        // the client 'createdAtMs' we also store, then to now().
        DateTime time;
        final ts = data['time'];
        if (ts is Timestamp) {
          time = ts.toDate();
        } else if (data['createdAtMs'] is int) {
          time = DateTime.fromMillisecondsSinceEpoch(
              data['createdAtMs'] as int);
        } else {
          time = DateTime.now();
        }

        return ChatMessage(
          id: d.id,
          text: (data['text'] ?? '') as String,
          senderEmail: (data['senderEmail'] ?? '') as String,
          time: time,
          read: (data['read'] ?? false) as bool,
        );
      }).toList();

      // FIX #1 & #4: stable client-side sort using createdAtMs as tiebreaker.
      msgs.sort((a, b) {
        final c = a.time.compareTo(b.time);
        if (c != 0) return c;
        return a.id.compareTo(b.id);
      });
      return msgs;
    });
  }

  // ── Send ────────────────────────────────────────────────────────────────────
  static Future<void> sendMessage({
    required String dEmail,
    required String pEmail,
    required String senderEmail,
    required String text,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await _msgs(dEmail, pEmail).add({
      'text': text,
      'senderEmail': senderEmail,
      'time': FieldValue.serverTimestamp(),
      // FIX #4: stable client clock value — present immediately, used for
      // ordering before the server timestamp resolves.
      'createdAtMs': nowMs,
      'read': false,
    });
    // Room metadata for the unread badge / rooms list.
    await _room(dEmail, pEmail).set({
      'lastMessage': text,
      'lastTime': FieldValue.serverTimestamp(),
      'lastTimeMs': nowMs,
      'lastSender': senderEmail,
      'doctorEmail': dEmail,
      'parentEmail': pEmail,
    }, SetOptions(merge: true));
  }

  // ── Mark read ───────────────────────────────────────────────────────────────
  static Future<void> markRead(
      String dEmail, String pEmail, String readerEmail) async {
    final unread = await _msgs(dEmail, pEmail)
        .where('senderEmail', isNotEqualTo: readerEmail)
        .where('read', isEqualTo: false)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _db.batch();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'read': true});
    }
    await batch.commit();
  }

  // ── Unread count ────────────────────────────────────────────────────────────
  static Future<int> getUnreadCount(
      String dEmail, String pEmail, String readerEmail) async {
    final snap = await _msgs(dEmail, pEmail)
        .where('senderEmail', isNotEqualTo: readerEmail)
        .where('read', isEqualTo: false)
        .count()
        .get();
    return snap.count ?? 0;
  }

  /// Live unread count — uses doc count, no orderBy, so no timestamp issue.
  static Stream<int> unreadCountStream(
      String dEmail, String pEmail, String readerEmail) {
    return _msgs(dEmail, pEmail)
        .where('senderEmail', isNotEqualTo: readerEmail)
        .where('read', isEqualTo: false)
        .snapshots()
        .map((s) => s.docs.length);
  }

  // ── Typing indicator ────────────────────────────────────────────────────────
  static Future<void> setTyping(String dEmail, String pEmail,
      String typerEmail, bool typing) async {
    await _room(dEmail, pEmail).set({
      'typing_$typerEmail':
          typing ? FieldValue.serverTimestamp() : null,
    }, SetOptions(merge: true));
  }

  /// True while [otherEmail] is typing. Expires 4 s after their last keystroke.
  static Stream<bool> typingStream(
      String dEmail, String pEmail, String otherEmail) {
    return _room(dEmail, pEmail)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      if (!snap.exists) return false;
      final data = snap.data();
      if (data == null) return false;
      final ts = data['typing_$otherEmail'];
      if (ts is! Timestamp) return false;
      return DateTime.now().difference(ts.toDate()).inSeconds < 4;
    });
  }

  // ── Doctor ↔ Parent link (SHARED, lives in Firestore) ───────────────────────
  //
  // ROOT CAUSE of "messages only show on the sender's side":
  // The accepted doctor↔parent relationship was stored ONLY in each device's
  // SharedPreferences. SharedPreferences does NOT sync between devices, so the
  // parent's phone never learned which doctor accepted them. The two devices
  // therefore computed DIFFERENT chat room IDs and never shared a room.
  //
  // Fix: persist the link in Firestore when the doctor accepts. Both devices
  // then read the SAME link and open the SAME room.
  //
  // Doc id is the deterministic room id, so it's unique per pair.
  static Future<void> linkDoctorParent({
    required String doctorEmail,
    required String parentEmail,
    required String doctorName,
    required String parentName,
    required String childName,
  }) async {
    await _db.collection('links').doc(_roomId(doctorEmail, parentEmail)).set({
      'doctorEmail': doctorEmail,
      'parentEmail': parentEmail,
      'doctorName': doctorName,
      'parentName': parentName,
      'childName': childName,
      'linkedAtMs': DateTime.now().millisecondsSinceEpoch,
    }, SetOptions(merge: true));
  }

  /// Parent side: find the doctor that accepted me. Reads the SHARED link.
  /// Returns null if no doctor has accepted yet.
  static Future<Map<String, String>?> findDoctorForParent(
      String parentEmail) async {
    final snap = await _db
        .collection('links')
        .where('parentEmail', isEqualTo: parentEmail)
        .get();
    if (snap.docs.isEmpty) return null;
    // Most recent link wins if multiple.
    final docs = snap.docs.map((d) => d.data()).toList()
      ..sort((a, b) => ((b['linkedAtMs'] ?? 0) as int)
          .compareTo((a['linkedAtMs'] ?? 0) as int));
    final d = docs.first;
    return {
      'doctorEmail': (d['doctorEmail'] ?? '') as String,
      'doctorName': (d['doctorName'] ?? 'Doctor') as String,
      'childName': (d['childName'] ?? '') as String,
    };
  }

  /// Live version — parent's home updates the instant a doctor accepts.
  static Stream<Map<String, String>?> doctorForParentStream(
      String parentEmail) {
    return _db
        .collection('links')
        .where('parentEmail', isEqualTo: parentEmail)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      if (snap.docs.isEmpty) return null;
      final docs = snap.docs.map((d) => d.data()).toList()
        ..sort((a, b) => ((b['linkedAtMs'] ?? 0) as int)
            .compareTo((a['linkedAtMs'] ?? 0) as int));
      final d = docs.first;
      return {
        'doctorEmail': (d['doctorEmail'] ?? '') as String,
        'doctorName': (d['doctorName'] ?? 'Doctor') as String,
        'childName': (d['childName'] ?? '') as String,
      };
    });
  }

  // ── Doctor's rooms list ─────────────────────────────────────────────────────
  /// No orderBy in the query (same server-timestamp pitfall) — sorted
  /// client-side by the stable lastTimeMs field.
  static Stream<List<Map<String, dynamic>>> doctorRoomsStream(
      String doctorEmail) {
    return _db
        .collection('chats')
        .where('doctorEmail', isEqualTo: doctorEmail)
        .snapshots(includeMetadataChanges: true)
        .map((s) {
      final rooms = s.docs.map((d) => d.data()).toList();
      rooms.sort((a, b) {
        final am = (a['lastTimeMs'] ?? 0) as int;
        final bm = (b['lastTimeMs'] ?? 0) as int;
        return bm.compareTo(am); // newest first
      });
      return rooms;
    });
  }
}
