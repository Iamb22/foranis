import 'dart:math';
import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../db/local_db.dart';
import '../models/models.dart';
import '../widgets/shared_widgets.dart';

// ── Add child ─────────────────────────────
class AddChildScreen extends StatefulWidget {
  const AddChildScreen({super.key});
  @override
  State<AddChildScreen> createState() => _AddChildScreenState();
}

class _AddChildScreenState extends State<AddChildScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl  = TextEditingController();
  String? _gender;
  DateTime? _date;

  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context, initialDate: DateTime(2018),
      firstDate: DateTime(2000), lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
          data: ThemeData().copyWith(colorScheme: const ColorScheme.light(primary: kOrange)), child: child!),
    );
    if (p != null) setState(() { _date = p; _dobCtrl.text = '${p.day}/${p.month}/${p.year}'; });
  }

  void _add() {
    if (_nameCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter the child name'))); return;
    }
    if (_date == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select date of birth'))); return;
    }
    if (_gender == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select gender'))); return;
    }
    Navigator.pop(context, Child(name: _nameCtrl.text, dateOfBirth: _date!, gender: _gender!));
  }

  Widget _gBtn(String g) {
    final sel = _gender == g;
    return GestureDetector(
      onTap: () => setState(() => _gender = g),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 120, height: 70,
        decoration: BoxDecoration(color: sel ? kOrange : Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Center(child: Text(g, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500,
            color: sel ? Colors.white : kHint))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 16),
            IconButton(icon: const Icon(Icons.chevron_left, size: 32), padding: EdgeInsets.zero,
                onPressed: () => Navigator.pop(context)),
            const SizedBox(height: 24),
            const Text('Adding a child',
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.black)),
            const SizedBox(height: 32),
            TextField(controller: _nameCtrl, decoration: kInputDecoration('Full Name')),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _pickDate,
              child: AbsorbPointer(
                child: TextField(controller: _dobCtrl,
                    decoration: kInputDecoration('Date of birth',
                        suffixIcon: const Icon(Icons.calendar_today, color: kHint, size: 20))),
              ),
            ),
            const SizedBox(height: 24),
            const Text('The gender', style: TextStyle(fontSize: 16, color: Colors.black87)),
            const SizedBox(height: 12),
            Row(children: [_gBtn('Male'), const SizedBox(width: 16), _gBtn('Female')]),
            const Spacer(),
            SizedBox(width: double.infinity, child: OrangeButton(label: 'Add', onTap: _add)),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

// ── Child mode ────────────────────────────
class ChildModeScreen extends StatelessWidget {
  final Child child;
  final String? pinCode;
  final String parentEmail;

  const ChildModeScreen({super.key, required this.child, required this.pinCode, required this.parentEmail});

  bool get _isBoy => child.gender == 'Male';
  Color get _bg      => _isBoy ? const Color(0xFF6EA8E0) : const Color(0xFFE87DC6);
  Color get _bgLight => _isBoy ? const Color(0xFF5B96D1) : const Color(0xFFD96DB5);
  Color get _card    => _isBoy ? const Color(0xFF7B9FD4) : const Color(0xFFD97FDB);

  Future<bool> _tryExit(BuildContext context) async {
    if (pinCode == null) return true;
    return await showDialog<bool>(
        context: context, builder: (_) => PinEntryDialog(pinCode: pinCode!)) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () => _tryExit(context),
      child: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Container(color: _bg),
          CustomPaint(painter: WavyPainter(color: _bgLight)),
          SafeArea(child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(children: [
                GestureDetector(
                  onTap: () async { final ok = await _tryExit(context); if (ok && context.mounted) Navigator.pop(context); },
                  child: const Icon(Icons.settings, color: Colors.white, size: 28),
                ),
                const Spacer(),
                Text(child.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              ]),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => QuestionnaireScreen(child: child, parentEmail: parentEmail))),
              child: Container(
                width: 220, height: 280,
                decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 20, offset: const Offset(0, 8))]),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 90, height: 90,
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.25), borderRadius: BorderRadius.circular(20)),
                      child: const Center(child: Text('🤖', style: TextStyle(fontSize: 52)))),
                  const SizedBox(height: 16),
                  const Text('Answer my', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                  const Text('questions', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.3), borderRadius: BorderRadius.circular(20)),
                    child: const Text('Tap me! 👆', style: TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                ]),
              ),
            ),
            const Spacer(), const Spacer(),
          ])),
        ]),
      ),
    );
  }
}

// ── Questionnaire ─────────────────────────
class QuestionnaireScreen extends StatefulWidget {
  final Child child;
  final String parentEmail;
  const QuestionnaireScreen({super.key, required this.child, required this.parentEmail});
  @override
  State<QuestionnaireScreen> createState() => _QuestionnaireScreenState();
}

class _QuestionnaireScreenState extends State<QuestionnaireScreen> with SingleTickerProviderStateMixin {
  List<Map<String, String>> _questions = [];
  int _current = 0;
  int? _selected;
  bool _done = false;
  final List<Map<String, dynamic>> _answers = [];
  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  bool get _isBoy => widget.child.gender == 'Male';
  Color get _primary   => _isBoy ? const Color(0xFF5B96D1) : const Color(0xFFD96DB5);
  Color get _secondary => _isBoy ? const Color(0xFF7B9FD4) : const Color(0xFFE099D4);

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeInOut);
    final all = List<Map<String, String>>.from(kAllQuestions)..shuffle(Random());
    _questions = all.take(10).toList();
    _animCtrl.forward();
  }

  @override
  void dispose() { _animCtrl.dispose(); super.dispose(); }

  void _next() {
    if (_selected == null) return;
    _answers.add({
      'question': _questions[_current]['q']!,
      'category': _questions[_current]['cat']!,
      'answer': _selected, 'label': kAnswerLabels[_selected!],
    });
    if (_current < 9) {
      _animCtrl.reset();
      setState(() { _current++; _selected = null; });
      _animCtrl.forward();
    } else { _finish(); }
  }

  Future<void> _finish() async {
    await LocalDB.saveChildAnswers(
        childName: widget.child.name, parentEmail: widget.parentEmail, answers: _answers);
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity, height: double.infinity,
        decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_primary, _secondary])),
        child: SafeArea(child: _done ? _buildDone() : _buildQuestion()),
      ),
    );
  }

  Widget _buildDone() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Text('🎉', style: TextStyle(fontSize: 80)),
        const SizedBox(height: 24),
        const Text('Great job!', style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
          child: const Text('Your answers have been saved!\nThe doctor will review them soon. 👨‍⚕️',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16, height: 1.6)),
        ),
        const SizedBox(height: 40),
        ElevatedButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Go back', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white, foregroundColor: _primary,
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)), elevation: 0,
          ),
        ),
      ]),
    ),
  );

  Widget _buildQuestion() {
    final q = _questions[_current];
    return FadeTransition(
      opacity: _fadeAnim,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Row(children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.close, color: Colors.white, size: 22)),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
              child: Text('${_current + 1} / 10',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: (_current + 1) / 10,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white), minHeight: 10,
            ),
          ),
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('🤖', style: TextStyle(fontSize: 40)), const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
              child: Text(q['cat']!, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 16),
          Container(
            width: double.infinity, padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 4))]),
            child: Text(q['q']!, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _primary, height: 1.4)),
          ),
          const SizedBox(height: 24),
          const Text('How often does this happen?',
              style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          ...List.generate(4, (i) {
            final sel = _selected == i;
            return GestureDetector(
              onTap: () => setState(() => _selected = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250), curve: Curves.easeOut,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                decoration: BoxDecoration(
                  color: sel ? Colors.white : Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: sel ? kAnswerColors[i] : Colors.transparent, width: 3),
                ),
                child: Row(children: [
                  Container(width: 12, height: 12,
                      decoration: BoxDecoration(color: kAnswerColors[i], shape: BoxShape.circle)),
                  const SizedBox(width: 12),
                  Text(kAnswerEmojis[i], style: const TextStyle(fontSize: 24)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kAnswerLabels[i], style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                        color: sel ? _primary : Colors.white)),
                    Text('($i)', style: TextStyle(fontSize: 12,
                        color: sel ? _primary.withOpacity(0.6) : Colors.white60)),
                  ])),
                  if (sel) Icon(Icons.check_circle, color: kAnswerColors[i], size: 26),
                ]),
              ),
            );
          }),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _selected != null ? _next : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: _primary,
                disabledBackgroundColor: Colors.white24, disabledForegroundColor: Colors.white54,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), elevation: 0,
              ),
              child: Text(
                _selected == null ? 'Pick an answer first 👆' : (_current < 9 ? 'Next question ➜' : 'Finish! 🎉'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
