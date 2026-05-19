// db/local_db.dart
import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class LocalDB {
  // ── Storage keys ──────────────────────────────────────────────────────────
  static const _uk  = 'users_v2';
  static const _lik = 'loggedInEmail';
  static const _ak  = 'child_answers_v2';
  static const _rk  = 'doctor_requests_v2';
  static const _ck  = 'parent_children_v2';
  static const _pk  = 'doctor_accepted_v2';
  static const _mk  = 'chat_msgs_v3';
  static const _sk  = 'doctor_sessions_v2';
  static const _tk  = 'typing_v2';
  static const _vk  = 'doctor_verifications_v1';

  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  // ── Users ─────────────────────────────────────────────────────────────────
  static Future<bool> registerUser({
    required String name, required String email,
    required String password, required String role,
  }) async {
    final p = await _p;
    final List u = jsonDecode(p.getString(_uk) ?? '[]');
    if (u.any((x) => x['email'] == email)) return false;
    u.add({'name': name, 'email': email, 'password': password, 'role': role});
    await p.setString(_uk, jsonEncode(u));
    return true;
  }

  static Future<Map<String, dynamic>?> loginUser({
    required String email, required String password,
  }) async {
    final p = await _p;
    final List u = jsonDecode(p.getString(_uk) ?? '[]');
    try {
      final user = u.firstWhere((x) => x['email'] == email && x['password'] == password);
      await p.setString(_lik, email);
      return Map<String, dynamic>.from(user);
    } catch (_) { return null; }
  }

  static Future<void> logout() async => (await _p).remove(_lik);

  static Future<Map<String, dynamic>?> getLoggedInUser() async {
    final p = await _p;
    final email = p.getString(_lik);
    if (email == null) return null;
    final List u = jsonDecode(p.getString(_uk) ?? '[]');
    try { return Map<String, dynamic>.from(u.firstWhere((x) => x['email'] == email)); }
    catch (_) { return null; }
  }

  static Future<List<Map<String, dynamic>>> getAllDoctors() async {
    final p = await _p;
    final List u = jsonDecode(p.getString(_uk) ?? '[]');
    return u.where((x) => x['role'] == 'Doctor')
        .map((x) => {'name': x['name'] as String, 'email': x['email'] as String})
        .toList();
  }

  // ── Children ──────────────────────────────────────────────────────────────
  static Future<List<Child>> getChildren(String email) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_ck) ?? '{}');
    return ((all[email] as List?) ?? [])
        .map((e) => Child.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<void> saveChildren(String email, List<Child> children) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_ck) ?? '{}');
    all[email] = children.map((c) => c.toJson()).toList();
    await p.setString(_ck, jsonEncode(all));
  }

  /// Remove one child (added by mistake) and persist. Returns the new list.
  /// Uses the exact same storage pattern as saveChildren, so it cannot
  /// affect any other data.
  static Future<List<Child>> removeChild(String email, Child child) async {
    final current = await getChildren(email);
    current.removeWhere((c) =>
        c.name == child.name &&
        c.gender == child.gender &&
        c.dateOfBirth == child.dateOfBirth);
    await saveChildren(email, current);
    return current;
  }

  // ── Child-mode PIN (persistent, per parent account) ───────────────────────
  // Stored under its own key, exactly like every other value in this file.
  // This is the ONLY persistence the PIN ever had — before, it lived only in
  // a setState variable and was lost on restart.
  static const _pinKey = 'child_mode_pin_v1';

  static Future<void> setChildPin(String email, String pin) async {
    final p = await _p;
    final Map<String, dynamic> all =
        jsonDecode(p.getString(_pinKey) ?? '{}');
    all[email] = pin;
    await p.setString(_pinKey, jsonEncode(all));
  }

  static Future<String?> getChildPin(String email) async {
    final p = await _p;
    final Map<String, dynamic> all =
        jsonDecode(p.getString(_pinKey) ?? '{}');
    final v = all[email];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  static Future<void> clearChildPin(String email) async {
    final p = await _p;
    final Map<String, dynamic> all =
        jsonDecode(p.getString(_pinKey) ?? '{}');
    all.remove(email);
    await p.setString(_pinKey, jsonEncode(all));
  }

  // ── Questionnaire answers ─────────────────────────────────────────────────
  static Future<void> saveChildAnswers({
    required String childName, required String parentEmail,
    required List<Map<String, dynamic>> answers,
  }) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_ak) ?? '{}');
    final key = '$parentEmail::$childName';
    final List ex = (all[key] as List?) ?? [];
    ex.add({'date': DateTime.now().toIso8601String(), 'answers': answers});
    all[key] = ex;
    await p.setString(_ak, jsonEncode(all));
  }

  static Future<Map<String, double>?> getChildScores({
    required String childName, required String parentEmail,
  }) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_ak) ?? '{}');
    final List sessions = (all['$parentEmail::$childName'] as List?) ?? [];
    if (sessions.isEmpty) return null;
    final List answers = sessions.last['answers'];
    final Map<String, List<int>> cats = {};
    for (final a in answers) {
      cats.putIfAbsent(a['category'], () => []).add((a['answer'] as num).toInt());
    }
    return cats.map((k, v) => MapEntry(k,
        double.parse((v.reduce((a, b) => a + b) / v.length).toStringAsFixed(2))));
  }

  static Future<int> getAnswerSessionCount({
    required String childName, required String parentEmail,
  }) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_ak) ?? '{}');
    return ((all['$parentEmail::$childName'] as List?) ?? []).length;
  }

  // ── Doctor patient requests ───────────────────────────────────────────────
  static Future<void> sendDoctorRequest({
    required String doctorEmail, required String childName,
    required String parentName, required String parentEmail,
    required int childAge, required String gender,
  }) async {
    final p = await _p;
    final List all = jsonDecode(p.getString(_rk) ?? '[]');
    if (all.any((r) =>
        r['doctorEmail'] == doctorEmail && r['childName'] == childName &&
        r['parentEmail'] == parentEmail && r['accepted'] == false)) return;
    all.add({
      'id': '${DateTime.now().millisecondsSinceEpoch}',
      'doctorEmail': doctorEmail, 'childName': childName, 'parentName': parentName,
      'parentEmail': parentEmail, 'childAge': childAge, 'gender': gender, 'accepted': false,
    });
    await p.setString(_rk, jsonEncode(all));
  }

  static Future<List<PatientRequest>> getPendingRequests(String doctorEmail) async {
    final p = await _p;
    final List all = jsonDecode(p.getString(_rk) ?? '[]');
    return all.where((r) => r['doctorEmail'] == doctorEmail && r['accepted'] == false)
        .map((r) => PatientRequest.fromJson(Map<String, dynamic>.from(r))).toList();
  }

  static Future<List<PatientRequest>> getAcceptedPatients(String doctorEmail) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_pk) ?? '{}');
    return ((all[doctorEmail] as List?) ?? [])
        .map((e) => PatientRequest.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<void> acceptRequest({
    required String doctorEmail, required String requestId,
  }) async {
    final p = await _p;
    final List allR = jsonDecode(p.getString(_rk) ?? '[]');
    Map<String, dynamic>? found;
    for (final r in allR) {
      if (r['id'] == requestId) {
        r['accepted'] = true; found = Map<String, dynamic>.from(r); break;
      }
    }
    await p.setString(_rk, jsonEncode(allR));
    if (found == null) return;
    final Map<String, dynamic> patAll = jsonDecode(p.getString(_pk) ?? '{}');
    final List ex = (patAll[doctorEmail] as List?) ?? [];
    if (!ex.any((e) => e['id'] == found!['id'])) ex.add(found);
    patAll[doctorEmail] = ex;
    await p.setString(_pk, jsonEncode(patAll));
  }

  static Future<void> declineRequest(String id) async {
    final p = await _p;
    final List all = jsonDecode(p.getString(_rk) ?? '[]');
    all.removeWhere((r) => r['id'] == id);
    await p.setString(_rk, jsonEncode(all));
  }

  static Future<Map<String, String>?> findDoctorForParent(String parentEmail) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_pk) ?? '{}');
    for (final entry in all.entries) {
      final List pts = (entry.value as List?) ?? [];
      if (pts.any((pt) => pt['parentEmail'] == parentEmail)) {
        return {'doctorEmail': entry.key};
      }
    }
    return null;
  }

  // ── Real-time chat ────────────────────────────────────────────────────────
  static String _chatKey(String a, String b) {
    final parts = [a, b]..sort();
    return parts.join('::');
  }

  static Future<List<ChatMessage>> getMessages(String dEmail, String pEmail) async {
    final p = await _p;
    final raw = p.getString('$_mk::${_chatKey(dEmail, pEmail)}');
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<void> sendMessage({
    required String dEmail, required String pEmail,
    required String senderEmail, required String text,
  }) async {
    final p = await _p;
    final key = '$_mk::${_chatKey(dEmail, pEmail)}';
    final List list = jsonDecode(p.getString(key) ?? '[]');
    list.add(ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}',
      text: text, senderEmail: senderEmail, time: DateTime.now(),
    ).toJson());
    await p.setString(key, jsonEncode(list));
  }

  static Future<void> markRead(String dEmail, String pEmail, String reader) async {
    final p = await _p;
    final key = '$_mk::${_chatKey(dEmail, pEmail)}';
    final raw = p.getString(key);
    if (raw == null) return;
    final List list = jsonDecode(raw);
    for (final m in list) { if (m['senderEmail'] != reader) m['read'] = true; }
    await p.setString(key, jsonEncode(list));
  }

  static Future<int> getUnreadCount(
      String dEmail, String pEmail, String reader) async {
    final msgs = await getMessages(dEmail, pEmail);
    return msgs.where((m) => m.senderEmail != reader && !m.read).length;
  }

  static Future<void> setTyping(
      String dEmail, String pEmail, String typer, bool typing) async {
    final p = await _p;
    await p.setString('$_tk::${_chatKey(dEmail, pEmail)}::$typer',
        jsonEncode({'typing': typing, 'ts': DateTime.now().millisecondsSinceEpoch}));
  }

  static Future<bool> isTyping(
      String dEmail, String pEmail, String typer) async {
    final p = await _p;
    final raw = p.getString('$_tk::${_chatKey(dEmail, pEmail)}::$typer');
    if (raw == null) return false;
    final data = jsonDecode(raw);
    return (data['typing'] as bool) &&
        DateTime.now().millisecondsSinceEpoch - (data['ts'] as int) < 4000;
  }

  // ── Doctor sessions ───────────────────────────────────────────────────────
  static Future<List<DoctorSession>> getSessions(String dEmail) async {
    final p = await _p;
    final raw = p.getString('$_sk::$dEmail');
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => DoctorSession.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static Future<void> _saveSessions(String dEmail, List<DoctorSession> s) async {
    final p = await _p;
    await p.setString('$_sk::$dEmail', jsonEncode(s.map((x) => x.toJson()).toList()));
  }

  static Future<void> addSession(String dEmail, DoctorSession s) async {
    final list = await getSessions(dEmail); list.add(s);
    await _saveSessions(dEmail, list);
  }

  static Future<void> updateSession(String dEmail, DoctorSession updated) async {
    final list = await getSessions(dEmail);
    final i = list.indexWhere((s) => s.id == updated.id);
    if (i != -1) list[i] = updated;
    await _saveSessions(dEmail, list);
  }

  static Future<void> deleteSession(String dEmail, String id) async {
    final list = await getSessions(dEmail);
    list.removeWhere((s) => s.id == id);
    await _saveSessions(dEmail, list);
  }

  // Aliases used by some screens
  static Future<List<DoctorSession>> getDoctorSessions(String doctorEmail) =>
      getSessions(doctorEmail);

  static Future<void> saveDoctorSession({
    required String doctorEmail, required DoctorSession session,
  }) => addSession(doctorEmail, session);

  static Future<int> getSessionCount({
    required String childName, required String parentEmail,
  }) async {
    final p = await _p;
    final matchingKeys = p.getKeys().where((k) => k.startsWith('$_sk::'));
    int count = 0;
    for (final key in matchingKeys) {
      final raw = p.getString(key);
      if (raw == null) continue;
      final sessions = (jsonDecode(raw) as List)
          .map((e) => DoctorSession.fromJson(Map<String, dynamic>.from(e)));
      count += sessions
          .where((s) => s.patientName == childName && s.parentEmail == parentEmail)
          .length;
    }
    return count;
  }

  // ── Admin: doctor verification ────────────────────────────────────────────
  /// Saves a doctor verification record with real file data.
  /// [photoBytes]  — base64-encoded image bytes (from image_picker)
  /// [certBytes]   — base64-encoded PDF bytes (from file_picker)
  static Future<void> submitVerification({
    required String email,
    required String name,
    required String photoFileName,
    required String photoBytes,
    required String certFileName,
    required int certFileSize,
  }) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_vk) ?? '{}');
    all[email] = DoctorVerification(
      email: email,
      name: name,
      status: 'pending',
      photoFileName: photoFileName,
      photoBytes: photoBytes,
      certFileName: certFileName,
      certFileSize: certFileSize,
      submittedAt: DateTime.now(),
    ).toJson();
    await p.setString(_vk, jsonEncode(all));
  }

  static Future<String> getVerificationStatus(String email) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_vk) ?? '{}');
    return (all[email]?['status'] as String?) ?? 'none';
  }

  static Future<List<DoctorVerification>> getAllVerifications() async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_vk) ?? '{}');
    final list = all.values
        .map((v) => DoctorVerification.fromJson(Map<String, dynamic>.from(v)))
        .toList();
    list.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
    return list;
  }

  static Future<void> setVerificationStatus({
    required String email, required String status,
  }) async {
    final p = await _p;
    final Map<String, dynamic> all = jsonDecode(p.getString(_vk) ?? '{}');
    if (all[email] == null) return;
    final v = DoctorVerification.fromJson(Map<String, dynamic>.from(all[email]));
    all[email] = v.copyWith(status: status, reviewedAt: DateTime.now()).toJson();
    await p.setString(_vk, jsonEncode(all));
  }
}
