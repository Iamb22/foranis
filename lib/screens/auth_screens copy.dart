import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../widgets/shared_widgets.dart';
import 'parent_home_screen.dart';
import 'doctor_home_screen.dart';

// ── Login ─────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _passVisible = false;
  String? _emailError, _loginError;
  bool _loading = false;

  @override
  void dispose() { _emailCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _login() async {
    setState(() {
      _loginError = null;
      _emailError = isValidEmail(_emailCtrl.text.trim())
          ? null : 'Enter a valid email (e.g. name@example.com)';
    });
    if (_emailError != null) return;
    setState(() => _loading = true);
    final user = await LocalDB.loginUser(
        email: _emailCtrl.text.trim(), password: _passCtrl.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (user == null) { setState(() => _loginError = 'Incorrect email or password'); return; }
    _navigate(user);
  }

  void _navigate(Map<String, dynamic> user) {
    final route = user['role'] == 'Parent'
        ? MaterialPageRoute(builder: (_) => ParentHomeScreen(
            parentEmail: user['email'], parentName: user['name']))
        : MaterialPageRoute(builder: (_) => DoctorHomeScreen(
            userName: user['name'] ?? 'Doctor', doctorEmail: user['email'] ?? ''));
    Navigator.pushReplacement(context, route);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 200),
                  const Center(child: Text('Ammel',
                      style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900))),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) { if (_emailError != null) setState(() => _emailError = null); },
                    decoration: kInputDecoration('Email Address',
                        prefixIcon: const Icon(Icons.mail_outline, color: kHint),
                        errorText: _emailError),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passCtrl, obscureText: !_passVisible,
                    onChanged: (_) => setState(() => _loginError = null),
                    decoration: kInputDecoration('Password',
                        suffixIcon: IconButton(
                          icon: Icon(_passVisible ? Icons.visibility : Icons.visibility_off, color: kHint),
                          onPressed: () => setState(() => _passVisible = !_passVisible),
                        )),
                  ),
                  if (_loginError != null) Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_loginError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: () {},
                        child: const Text('Forget password?', style: TextStyle(color: kBlueText, fontSize: 14))),
                  ),
                  SizedBox(width: double.infinity, child: OrangeButton(label: 'Log In', onTap: _login, loading: _loading)),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sign Up ───────────────────────────────
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _nameCtrl  = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _passVisible = false;
  String? _emailError, _regError, _role;
  bool _loading = false;

  @override
  void dispose() { _nameCtrl.dispose(); _emailCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _create() async {
    setState(() {
      _regError = null;
      _emailError = isValidEmail(_emailCtrl.text.trim())
          ? null : 'Enter a valid email (e.g. name@example.com)';
    });
    if (_role == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select Parent or Doctor'))); return;
    }
    if (_emailError != null || _nameCtrl.text.isEmpty || _passCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill all fields'))); return;
    }
    setState(() => _loading = true);
    final ok = await LocalDB.registerUser(
        name: _nameCtrl.text.trim(), email: _emailCtrl.text.trim(),
        password: _passCtrl.text, role: _role!);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!ok) { setState(() => _regError = 'An account with this email already exists'); return; }
    if (_role == 'Doctor') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DoctorUploadScreen()));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Account created! Please log in.')));
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
    }
  }

  Widget _roleBtn(String role) {
    final sel = _role == role;
    return GestureDetector(
      onTap: () => setState(() => _role = role),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 120, height: 80,
        decoration: BoxDecoration(
            color: sel ? kOrange : Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Center(child: Text(role,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500,
                color: sel ? Colors.white : kHint))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 16),
              IconButton(icon: const Icon(Icons.chevron_left, size: 32), padding: EdgeInsets.zero,
                  onPressed: () => Navigator.pop(context)),
              const SizedBox(height: 12),
              const Center(child: Text('Ammel', style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900))),
              const SizedBox(height: 16),
              const Text('Join our community of parents and healthcare professionals dedicated to nurturing the next generation',
                  style: TextStyle(fontSize: 15, color: Colors.black87, height: 1.5)),
              const SizedBox(height: 32),
              TextField(controller: _nameCtrl, decoration: kInputDecoration('Full Name')),
              const SizedBox(height: 16),
              TextField(
                controller: _emailCtrl, keyboardType: TextInputType.emailAddress,
                onChanged: (_) { if (_emailError != null) setState(() => _emailError = null); },
                decoration: kInputDecoration('Email Address', errorText: _emailError),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passCtrl, obscureText: !_passVisible,
                decoration: kInputDecoration('Password',
                    suffixIcon: IconButton(
                      icon: Icon(_passVisible ? Icons.visibility : Icons.visibility_off, color: kHint),
                      onPressed: () => setState(() => _passVisible = !_passVisible),
                    )),
              ),
              if (_regError != null) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_regError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
              ),
              const SizedBox(height: 24),
              const Text("i'm a :", style: TextStyle(fontSize: 16, color: Colors.black87)),
              const SizedBox(height: 12),
              Row(children: [_roleBtn('Parent'), const SizedBox(width: 16), _roleBtn('Doctor')]),
              const SizedBox(height: 32),
              SizedBox(width: double.infinity,
                  child: OrangeButton(label: 'Create Account', onTap: _create, loading: _loading)),
              const SizedBox(height: 40),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── Doctor upload ─────────────────────────
class DoctorUploadScreen extends StatelessWidget {
  const DoctorUploadScreen({super.key});

  Widget _uploadTile(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      const Icon(Icons.upload_file, size: 32, color: kOrange),
      const SizedBox(width: 16),
      Expanded(child: Text(label, style: const TextStyle(color: kHint, fontSize: 15))),
      const Icon(Icons.arrow_forward_ios, color: kHint, size: 20),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 32),
            Center(child: Container(
              width: 150, height: 150,
              decoration: BoxDecoration(shape: BoxShape.circle,
                  border: Border.all(color: kOrange, width: 4)),
              child: const Center(child: Icon(Icons.medical_services, size: 80, color: kOrange)),
            )),
            const SizedBox(height: 36),
            const Text('Please Doctor Enter :',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            const SizedBox(height: 28),
            const Text('Upload your image:', style: TextStyle(fontSize: 16, color: Colors.black87)),
            const SizedBox(height: 10),
            _uploadTile('Tap to upload photo'),
            const SizedBox(height: 24),
            const Text('Upload your medical certificate :',
                style: TextStyle(fontSize: 16, color: Colors.black87)),
            const SizedBox(height: 10),
            _uploadTile('Tap to upload certificate'),
            const Spacer(),
            SizedBox(width: double.infinity,
                child: OrangeButton(label: 'Enter', onTap: () =>
                    Navigator.pushAndRemoveUntil(context,
                        MaterialPageRoute(builder: (_) => const ThankYouScreen()), (r) => false))),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

// ── Thank you ─────────────────────────────
class ThankYouScreen extends StatelessWidget {
  const ThankYouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: Padding(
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
        ),
      ),
    );
  }
}
