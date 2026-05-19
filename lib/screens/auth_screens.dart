// screens/auth_screens.dart
// Dependencies: image_picker, permission_handler
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../widgets/shared_widgets.dart';
import 'parent_home_screen.dart';
import 'doctor_home_screen.dart';
import 'admin_screen.dart';

// ── Login ─────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override State<LoginScreen> createState() => _LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _passVisible = false;
  String? _emailError, _loginError;
  bool _loading = false;

  @override void dispose() { _emailCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _login() async {
    if (_emailCtrl.text.trim() == 'ADMINE' && _passCtrl.text == 'AD@MINE') {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminScreen()));
      return;
    }
    setState(() {
      _loginError = null;
      _emailError = isValidEmail(_emailCtrl.text.trim()) ? null : 'Enter a valid email';
    });
    if (_emailError != null) return;
    setState(() => _loading = true);
    final user = await LocalDB.loginUser(email: _emailCtrl.text.trim(), password: _passCtrl.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (user == null) { setState(() => _loginError = 'Incorrect email or password'); return; }
    if (user['role'] == 'Doctor') {
      final status = await LocalDB.getVerificationStatus(_emailCtrl.text.trim());
      if (!mounted) return;
      if (status == 'pending' || status == 'none') {
        setState(() => _loginError = 'Your account is pending admin approval.'); return;
      }
      if (status == 'rejected') {
        setState(() => _loginError = 'Your account was rejected. Contact support.'); return;
      }
    }
    _navigate(user);
  }

  void _navigate(Map<String, dynamic> user) => Navigator.pushReplacement(context,
      user['role'] == 'Parent'
          ? MaterialPageRoute(builder: (_) => ParentHomeScreen(parentEmail: user['email'], parentName: user['name']))
          : MaterialPageRoute(builder: (_) => DoctorHomeScreen(userName: user['name'] ?? 'Doctor', doctorEmail: user['email'] ?? '')));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kBackground,
    body: SafeArea(child: SingleChildScrollView(child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 80),
          Center(
            child: Image.asset(
              'assets/logo.png',
              width: 160,
              height: 160,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 12),
          const Center(child: Text('Ammel', style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900))),
          const SizedBox(height: 32),
          TextField(
            controller: _emailCtrl, keyboardType: TextInputType.emailAddress,
            onChanged: (_) { if (_emailError != null) setState(() => _emailError = null); },
            decoration: kInputDecoration('Email Address',
                prefixIcon: const Icon(Icons.mail_outline, color: kHint), errorText: _emailError),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passCtrl, obscureText: !_passVisible,
            onChanged: (_) => setState(() => _loginError = null),
            decoration: kInputDecoration('Password', suffixIcon: IconButton(
              icon: Icon(_passVisible ? Icons.visibility : Icons.visibility_off, color: kHint),
              onPressed: () => setState(() => _passVisible = !_passVisible),
            )),
          ),
          if (_loginError != null) Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(_loginError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
          const SizedBox(height: 16),
          OrangeButton(label: 'Log In', onTap: _login, loading: _loading),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text("Don't have an account? ", style: TextStyle(color: Colors.black87, fontSize: 14)),
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignUpScreen())),
              child: const Text('Sign Up', style: TextStyle(color: kBlueText, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 40),
        ],
      )),
    ))),
  );
}

// ── Sign Up ───────────────────────────────
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override State<SignUpScreen> createState() => _SignUpScreenState();
}
class _SignUpScreenState extends State<SignUpScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _passVisible = false;
  String? _emailError, _regError, _role;
  bool _loading = false;

  @override void dispose() { _nameCtrl.dispose(); _emailCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _create() async {
    setState(() {
      _regError = null;
      _emailError = isValidEmail(_emailCtrl.text.trim()) ? null : 'Enter a valid email';
    });
    if (_role == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select Parent or Doctor'))); return; }
    if (_emailError != null || _nameCtrl.text.isEmpty || _passCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill all fields'))); return;
    }
    setState(() => _loading = true);
    final ok = await LocalDB.registerUser(name: _nameCtrl.text.trim(), email: _emailCtrl.text.trim(), password: _passCtrl.text, role: _role!);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!ok) { setState(() => _regError = 'An account with this email already exists'); return; }
    if (_role == 'Doctor') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => DoctorUploadScreen(doctorEmail: _emailCtrl.text.trim(), doctorName: _nameCtrl.text.trim())));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Account created! Please log in.')));
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
    }
  }

  Widget _roleBtn(String role) {
    final sel = _role == role;
    return GestureDetector(
      onTap: () => setState(() => _role = role),
      child: AnimatedContainer(duration: const Duration(milliseconds: 200),
        width: 120, height: 80,
        decoration: BoxDecoration(color: sel ? kOrange : Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Center(child: Text(role, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: sel ? Colors.white : kHint)))),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kBackground,
    body: SafeArea(child: SingleChildScrollView(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        IconButton(icon: const Icon(Icons.chevron_left, size: 32), padding: EdgeInsets.zero, onPressed: () => Navigator.pop(context)),
        const SizedBox(height: 12),
        const Center(child: Text('Ammel', style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900))),
        const SizedBox(height: 16),
        const Text('Join our community of parents and healthcare professionals dedicated to nurturing the next generation',
            style: TextStyle(fontSize: 15, color: Colors.black87, height: 1.5)),
        const SizedBox(height: 32),
        TextField(controller: _nameCtrl, decoration: kInputDecoration('Full Name')),
        const SizedBox(height: 16),
        TextField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress,
            onChanged: (_) { if (_emailError != null) setState(() => _emailError = null); },
            decoration: kInputDecoration('Email Address', errorText: _emailError)),
        const SizedBox(height: 16),
        TextField(controller: _passCtrl, obscureText: !_passVisible,
            decoration: kInputDecoration('Password', suffixIcon: IconButton(
              icon: Icon(_passVisible ? Icons.visibility : Icons.visibility_off, color: kHint),
              onPressed: () => setState(() => _passVisible = !_passVisible)))),
        if (_regError != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text(_regError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
        const SizedBox(height: 24),
        const Text("i'm a :", style: TextStyle(fontSize: 16, color: Colors.black87)),
        const SizedBox(height: 12),
        Row(children: [_roleBtn('Parent'), const SizedBox(width: 16), _roleBtn('Doctor')]),
        const SizedBox(height: 32),
        OrangeButton(label: 'Create Account', onTap: _create, loading: _loading),
        const SizedBox(height: 40),
      ]),
    ))),
  );
}

// ── Doctor upload ─────────────────────────
// Uses image_picker ONLY — no file_picker needed.
// Profile photo  → gallery or camera   (required)
// Certificate    → gallery or camera   (required — take a photo/scan of the doc)
// Submit is DISABLED until both are picked.
class DoctorUploadScreen extends StatefulWidget {
  final String doctorEmail, doctorName;
  const DoctorUploadScreen({super.key, required this.doctorEmail, required this.doctorName});
  @override State<DoctorUploadScreen> createState() => _DoctorUploadScreenState();
}
class _DoctorUploadScreenState extends State<DoctorUploadScreen> {
  final _picker = ImagePicker();

  String _photoFileName = '', _photoBytes = '';
  String _certFileName  = '', _certBytes  = '';
  bool _submitting = false;

  bool get _canSubmit => _photoBytes.isNotEmpty && _certBytes.isNotEmpty;

  // ── Source picker sheet ───────────────────────────────────────────────────
  Future<ImageSource?> _sourceSheet(String title) =>
      showModalBottomSheet<ImageSource>(
        context: context,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: kOrange),
            title: const Text('Gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined, color: kOrange),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          const SizedBox(height: 8),
        ])),
      );

  // Requests the right runtime permission for the chosen source.
  // ROOT CAUSE of "only one picture can be opened": on real Android devices
  // the manifest permission alone is not enough — camera/gallery access must
  // be GRANTED at runtime. If it isn't, that source silently fails to open
  // while the other still works. This requests it, and if the user has
  // permanently denied it, sends them to app settings to enable it.
  Future<bool> _ensurePermission(ImageSource src) async {
    final Permission perm =
        src == ImageSource.camera ? Permission.camera : Permission.photos;

    var status = await perm.status;
    if (status.isGranted || status.isLimited) return true;

    if (status.isDenied) {
      status = await perm.request();
      if (status.isGranted || status.isLimited) return true;
    }

    // For gallery on older Android, photos maps to storage — try that too.
    if (src == ImageSource.gallery && !status.isGranted) {
      final storage = await Permission.storage.request();
      if (storage.isGranted) return true;
    }

    if (!mounted) return false;
    if (status.isPermanentlyDenied) {
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Permission needed'),
          content: Text(src == ImageSource.camera
              ? 'Camera access is turned off. Enable it in Settings to take a photo.'
              : 'Photo access is turned off. Enable it in Settings to pick an image.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Open Settings')),
          ],
        ),
      );
      if (go == true) await openAppSettings();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(src == ImageSource.camera
            ? 'Camera permission denied.'
            : 'Photo permission denied.'),
      ));
    }
    return false;
  }

  Future<void> _pickPhoto() async {
    final src = await _sourceSheet('Choose photo source');
    if (src == null) return;
    if (!await _ensurePermission(src)) return;
    final xf = await _picker.pickImage(source: src, imageQuality: 80, maxWidth: 800);
    if (xf == null) return;
    final bytes = await xf.readAsBytes();
    setState(() { _photoFileName = xf.name; _photoBytes = base64Encode(bytes); });
  }

  Future<void> _pickCert() async {
    final src = await _sourceSheet('Upload certificate photo or scan');
    if (src == null) return;
    if (!await _ensurePermission(src)) return;
    final xf = await _picker.pickImage(source: src, imageQuality: 85, maxWidth: 1600);
    if (xf == null) return;
    final bytes = await xf.readAsBytes();
    setState(() { _certFileName = xf.name; _certBytes = base64Encode(bytes); });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);
    await LocalDB.submitVerification(
      email: widget.doctorEmail, name: widget.doctorName,
      photoFileName: _photoFileName, photoBytes: _photoBytes,
      certFileName: _certFileName, certFileSize: _certBytes.length,
    );
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const ThankYouScreen()), (r) => false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kBackground,
    body: SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 32),

        // ── Live photo avatar ──────────────────────────────────────────
        Center(child: GestureDetector(
          onTap: _pickPhoto,
          child: Stack(children: [
            Container(
              width: 150, height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _photoBytes.isNotEmpty ? Colors.green : kOrange, width: 4),
                color: Colors.white,
              ),
              clipBehavior: Clip.antiAlias,
              child: _photoBytes.isNotEmpty
                  ? Image.memory(base64Decode(_photoBytes), fit: BoxFit.cover)
                  : const Center(child: Icon(Icons.medical_services, size: 70, color: kOrange)),
            ),
            Positioned(bottom: 6, right: 6, child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                  color: _photoBytes.isNotEmpty ? Colors.green : kOrange,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2)),
              child: Icon(_photoBytes.isNotEmpty ? Icons.check : Icons.camera_alt, color: Colors.white, size: 18),
            )),
          ]),
        )),
        if (_photoFileName.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6),
              child: Center(child: Text(_photoFileName, style: const TextStyle(fontSize: 11, color: kHint)))),

        const SizedBox(height: 28),
        const Text('Please Doctor Enter :', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 28),

        // ── Photo tile ────────────────────────────────────────────────
        _SectionLabel(label: 'Profile Photo', done: _photoBytes.isNotEmpty, required: true),
        const SizedBox(height: 8),
        _UploadTile(
          icon: Icons.image_outlined,
          title: _photoBytes.isNotEmpty ? _photoFileName : 'Tap to upload photo',
          subtitle: _photoBytes.isNotEmpty ? 'Photo ready ✓' : 'Pick from gallery or take a photo',
          done: _photoBytes.isNotEmpty, onTap: _pickPhoto,
          preview: _photoBytes.isNotEmpty
              ? ClipRRect(borderRadius: BorderRadius.circular(8),
                  child: Image.memory(base64Decode(_photoBytes), width: 48, height: 48, fit: BoxFit.cover))
              : null,
        ),
        const SizedBox(height: 24),

        // ── Certificate tile ──────────────────────────────────────────
        _SectionLabel(label: 'Medical Certificate', done: _certBytes.isNotEmpty, required: true),
        const SizedBox(height: 8),
        _UploadTile(
          icon: Icons.badge_outlined,
          title: _certBytes.isNotEmpty ? _certFileName : 'Tap to upload certificate',
          subtitle: _certBytes.isNotEmpty ? 'Certificate ready ✓' : 'Take a photo or scan of your certificate',
          done: _certBytes.isNotEmpty, onTap: _pickCert,
          preview: _certBytes.isNotEmpty
              ? ClipRRect(borderRadius: BorderRadius.circular(8),
                  child: Image.memory(base64Decode(_certBytes), width: 48, height: 48, fit: BoxFit.cover))
              : null,
        ),
        const SizedBox(height: 16),

        // ── Hint banner ───────────────────────────────────────────────
        if (!_canSubmit) Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
              color: Colors.orange.shade50, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.shade200)),
          child: Row(children: [
            const Icon(Icons.info_outline, color: kOrange, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(
              _photoBytes.isEmpty && _certBytes.isEmpty ? 'Upload both your photo and certificate to continue.'
                  : _photoBytes.isEmpty ? 'Upload your profile photo to continue.'
                  : 'Upload your medical certificate to continue.',
              style: const TextStyle(fontSize: 13, color: kOrange))),
          ]),
        ),

        const SizedBox(height: 32),
        OrangeButton(label: 'Submit for Review', onTap: _canSubmit ? _submit : null, loading: _submitting),
        const SizedBox(height: 40),
      ]),
    )),
  );
}

// ── Section label helper ──────────────────
class _SectionLabel extends StatelessWidget {
  final String label; final bool done, required;
  const _SectionLabel({required this.label, required this.done, this.required = false});
  @override
  Widget build(BuildContext context) => Row(children: [
    Text(label, style: const TextStyle(fontSize: 16, color: Colors.black87, fontWeight: FontWeight.w500)),
    if (required) const Text(' *', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
    const Spacer(),
    if (done) const Icon(Icons.check_circle, color: Colors.green, size: 18),
  ]);
}

// ── Upload tile helper ────────────────────
class _UploadTile extends StatelessWidget {
  final IconData icon; final String title, subtitle;
  final bool done; final VoidCallback onTap; final Widget? preview;
  const _UploadTile({required this.icon, required this.title, required this.subtitle,
      required this.done, required this.onTap, this.preview});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(14),
        border: Border.all(color: done ? Colors.green : Colors.transparent, width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
      ),
      child: Row(children: [
        Container(width: 48, height: 48,
            decoration: BoxDecoration(
                color: done ? Colors.green.withOpacity(0.1) : kOrange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10)),
            child: preview ?? Icon(icon, size: 26, color: done ? Colors.green : kOrange)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: done ? Colors.black87 : kHint)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 12, color: done ? Colors.green : kHint)),
        ])),
        const SizedBox(width: 8),
        Icon(done ? Icons.check_circle : Icons.arrow_forward_ios,
            size: done ? 22 : 16, color: done ? Colors.green : kHint),
      ]),
    ),
  );
}

// ── Thank you ─────────────────────────────
class ThankYouScreen extends StatelessWidget {
  const ThankYouScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kBackground,
    body: SafeArea(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Spacer(),
        const Text('Thank you for following the instructions',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, height: 1.3)),
        const SizedBox(height: 48),
        const Text('We will send an email to confirm the creation of an account for a qualified doctor',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, height: 1.4)),
        const Spacer(),
        Center(child: OrangeButton(
          label: 'Return To Login Page',
          onTap: () => Navigator.pushAndRemoveUntil(context,
              MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false),
        )),
        const SizedBox(height: 60),
      ]),
    )),
  );
}
