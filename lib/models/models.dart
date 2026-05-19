// models/models.dart
//
// ── FIX APPLIED ──────────────────────────────────────────────────────────────
// DoctorVerification.copyWith() now accepts photoBytes so that
// LocalDB.getVerificationWithPhoto() can rehydrate the large blob that is
// stored under a separate SharedPreferences key (see local_db.dart FIX #6).
// ─────────────────────────────────────────────────────────────────────────────

class Child {
  final String name;
  final DateTime dateOfBirth;
  final String gender;

  Child({required this.name, required this.dateOfBirth, required this.gender});

  Map<String, dynamic> toJson() => {
        'name': name,
        'dob': dateOfBirth.toIso8601String(),
        'gender': gender,
      };

  factory Child.fromJson(Map<String, dynamic> j) => Child(
        name: j['name'],
        dateOfBirth: DateTime.parse(j['dob']),
        gender: j['gender'],
      );
}

class PatientRequest {
  final String id, childName, parentName, parentEmail, gender;
  final int childAge;
  bool accepted;

  PatientRequest({
    required this.id,
    required this.childName,
    required this.parentName,
    required this.parentEmail,
    required this.childAge,
    required this.gender,
    this.accepted = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'childName': childName,
        'parentName': parentName,
        'parentEmail': parentEmail,
        'childAge': childAge,
        'gender': gender,
        'accepted': accepted,
      };

  factory PatientRequest.fromJson(Map<String, dynamic> j) => PatientRequest(
        id: j['id'],
        childName: j['childName'],
        parentName: j['parentName'],
        parentEmail: j['parentEmail'] ?? '',
        childAge: j['childAge'],
        gender: j['gender'],
        accepted: j['accepted'] ?? false,
      );
}

class DoctorSession {
  final String id, patientName, parentName, parentEmail, notes;
  final DateTime dateTime;

  DoctorSession({
    required this.id,
    required this.patientName,
    required this.parentName,
    required this.parentEmail,
    required this.dateTime,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'patientName': patientName,
        'parentName': parentName,
        'parentEmail': parentEmail,
        'dateTime': dateTime.toIso8601String(),
        'notes': notes,
      };

  factory DoctorSession.fromJson(Map<String, dynamic> j) => DoctorSession(
        id: j['id'],
        patientName: j['patientName'],
        parentName: j['parentName'],
        parentEmail: j['parentEmail'] ?? '',
        dateTime: DateTime.parse(j['dateTime']),
        notes: j['notes'],
      );

  DoctorSession copyWith({
    String? patientName,
    String? parentName,
    String? parentEmail,
    DateTime? dateTime,
    String? notes,
  }) =>
      DoctorSession(
        id: id,
        patientName: patientName ?? this.patientName,
        parentName: parentName ?? this.parentName,
        parentEmail: parentEmail ?? this.parentEmail,
        dateTime: dateTime ?? this.dateTime,
        notes: notes ?? this.notes,
      );
}

class ChatMessage {
  final String id, text, senderEmail;
  final DateTime time;
  final bool read;
  final bool? _isMe;

  ChatMessage({
    String? id,
    required this.text,
    String? senderEmail,
    required this.time,
    this.read = false,
    bool? isMe,
  })  : id = id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        senderEmail = senderEmail ?? '',
        _isMe = isMe;

  bool get isMe => _isMe ?? false;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'senderEmail': senderEmail,
        'time': time.toIso8601String(),
        'read': read,
        'isMe': isMe,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'],
        text: j['text'],
        senderEmail: j['senderEmail'],
        time: DateTime.parse(j['time']),
        read: j['read'] ?? false,
        isMe: j['isMe'] ?? false,
      );

  factory ChatMessage.fromFirestore(String docId, Map<String, dynamic> d) {
    final ts = d['time'];
    final DateTime time =
        ts == null ? DateTime.now() : (ts as dynamic).toDate() as DateTime;
    return ChatMessage(
      id: docId,
      text: d['text'] ?? '',
      senderEmail: d['senderEmail'] ?? '',
      time: time,
      read: d['read'] ?? false,
    );
  }
}

// ── Admin verification ────────────────────────────────────────────────────────
/// Status values: 'pending' | 'approved' | 'rejected'
class DoctorVerification {
  final String email, name, status;
  final String photoFileName;
  final String photoBytes; // may be empty when loaded from metadata-only key
  final String certFileName;
  final int certFileSize;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  DoctorVerification({
    required this.email,
    required this.name,
    required this.status,
    required this.photoFileName,
    required this.photoBytes,
    required this.certFileName,
    required this.certFileSize,
    required this.submittedAt,
    this.reviewedAt,
  });

  Map<String, dynamic> toJson() => {
        'email': email,
        'name': name,
        'status': status,
        'photoFileName': photoFileName,
        'photoBytes': photoBytes,
        'certFileName': certFileName,
        'certFileSize': certFileSize,
        'submittedAt': submittedAt.toIso8601String(),
        'reviewedAt': reviewedAt?.toIso8601String(),
      };

  factory DoctorVerification.fromJson(Map<String, dynamic> j) =>
      DoctorVerification(
        email: j['email'] ?? '',
        name: j['name'] ?? '',
        status: j['status'] ?? 'pending',
        photoFileName: j['photoFileName'] ?? j['photoLabel'] ?? '',
        photoBytes: j['photoBytes'] ?? '',
        certFileName: j['certFileName'] ?? j['certLabel'] ?? '',
        certFileSize: j['certFileSize'] ?? 0,
        submittedAt: DateTime.parse(j['submittedAt']),
        reviewedAt: j['reviewedAt'] != null
            ? DateTime.parse(j['reviewedAt'])
            : null,
      );

  // FIX: photoBytes added to copyWith so the large blob can be rehydrated
  // after being loaded from its separate SharedPreferences key.
  DoctorVerification copyWith({
    String? status,
    DateTime? reviewedAt,
    String? photoBytes,
  }) =>
      DoctorVerification(
        email: email,
        name: name,
        photoFileName: photoFileName,
        photoBytes: photoBytes ?? this.photoBytes,
        certFileName: certFileName,
        certFileSize: certFileSize,
        submittedAt: submittedAt,
        status: status ?? this.status,
        reviewedAt: reviewedAt ?? this.reviewedAt,
      );
}
