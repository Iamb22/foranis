import 'package:flutter/material.dart';
import '../constants/constants.dart';

// ── Orange primary button ─────────────────
class OrangeButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool loading;

  const OrangeButton({super.key, required this.label, this.onTap, this.loading = false});

  @override
  Widget build(BuildContext context) => ElevatedButton(
    onPressed: loading ? null : onTap,
    style: ElevatedButton.styleFrom(
      backgroundColor: kOrange, foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 0,
    ),
    child: loading
        ? const SizedBox(height: 20, width: 20,
            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
        : Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
  );
}

// ── PIN set dialog ────────────────────────
class PinSetDialog extends StatefulWidget {
  final String? currentPin;
  final Function(String) onPinChanged;
  const PinSetDialog({super.key, required this.currentPin, required this.onPinChanged});
  @override
  State<PinSetDialog> createState() => _PinSetDialogState();
}

class _PinSetDialogState extends State<PinSetDialog> {
  final _ctrl = TextEditingController();
  String? _err;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.currentPin == null ? 'Set Pin Code' : 'Change Pin'),
    content: TextField(
      controller: _ctrl,
      keyboardType: TextInputType.number,
      maxLength: 4, obscureText: true,
      decoration: InputDecoration(hintText: '4-digit pin', errorText: _err,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Colors.black54))),
      ElevatedButton(
        onPressed: () {
          if (_ctrl.text.length == 4) {
            widget.onPinChanged(_ctrl.text);
            Navigator.pop(context);
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Pin code saved!')));
          } else {
            setState(() => _err = 'Pin must be 4 digits');
          }
        },
        style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
        child: const Text('Save'),
      ),
    ],
  );
}

// ── PIN entry dialog ──────────────────────
class PinEntryDialog extends StatefulWidget {
  final String pinCode;
  const PinEntryDialog({super.key, required this.pinCode});
  @override
  State<PinEntryDialog> createState() => _PinEntryDialogState();
}

class _PinEntryDialogState extends State<PinEntryDialog> {
  final _ctrl = TextEditingController();
  String? _err;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Enter Pin Code'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('Enter your pin to return to parent mode',
          style: TextStyle(color: Colors.black54, fontSize: 13)),
      const SizedBox(height: 16),
      TextField(
        controller: _ctrl, keyboardType: TextInputType.number,
        maxLength: 4, obscureText: true, autofocus: true,
        decoration: InputDecoration(hintText: '••••', errorText: _err,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
      ),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel', style: TextStyle(color: Colors.black54))),
      ElevatedButton(
        onPressed: () {
          if (_ctrl.text == widget.pinCode) Navigator.pop(context, true);
          else setState(() => _err = 'Wrong pin. Try again');
        },
        style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
        child: const Text('Unlock'),
      ),
    ],
  );
}

// ── Language dialog ───────────────────────
class LangDialog extends StatefulWidget {
  final String current;
  const LangDialog({super.key, required this.current});
  @override
  State<LangDialog> createState() => _LangDialogState();
}

class _LangDialogState extends State<LangDialog> {
  late String _sel;
  static const _langs = [
    {'code': 'English', 'label': 'English',  'flag': '🇬🇧'},
    {'code': 'Arabic',  'label': 'العربية',  'flag': '🇩🇿'},
    {'code': 'French',  'label': 'Français', 'flag': '🇫🇷'},
  ];

  @override
  void initState() { super.initState(); _sel = widget.current; }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Select Language', style: TextStyle(fontWeight: FontWeight.bold)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: _langs.map((l) {
        final sel = _sel == l['code'];
        return GestureDetector(
          onTap: () => setState(() => _sel = l['code']!),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: sel ? kOrange.withOpacity(0.12) : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: sel ? kOrange : Colors.transparent, width: 2),
            ),
            child: Row(children: [
              Text(l['flag']!, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Text(l['label']!, style: TextStyle(fontSize: 16,
                  fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
              const Spacer(),
              if (sel) const Icon(Icons.check_circle, color: kOrange, size: 20),
            ]),
          ),
        );
      }).toList(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Colors.black54))),
      ElevatedButton(
        onPressed: () {
          appLanguage.value = _sel;
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Language set to $_sel'),
                backgroundColor: kOrange, duration: const Duration(seconds: 2)),
          );
        },
        style: ElevatedButton.styleFrom(backgroundColor: kOrange, foregroundColor: Colors.white),
        child: const Text('Save'),
      ),
    ],
  );
}

// ── Wavy painter (child mode bg) ──────────
class WavyPainter extends CustomPainter {
  final Color color;
  WavyPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final w = size.width; final h = size.height;
    final p1 = Path()
      ..moveTo(0, h * 0.25)
      ..cubicTo(w * 0.3, h * 0.15, w * 0.6, h * 0.35, w, h * 0.22)
      ..lineTo(w, 0)..lineTo(0, 0)..close();
    canvas.drawPath(p1, p);
    final p2 = Path()
      ..moveTo(0, h * 0.55)
      ..cubicTo(w * 0.25, h * 0.48, w * 0.7, h * 0.62, w, h * 0.5)
      ..cubicTo(w * 0.7, h * 0.62, w * 0.3, h * 0.72, 0, h * 0.65)
      ..close();
    canvas.drawPath(p2, p);
    final p3 = Path()
      ..moveTo(0, h * 0.85)
      ..cubicTo(w * 0.4, h * 0.78, w * 0.7, h * 0.9, w, h * 0.82)
      ..lineTo(w, h)..lineTo(0, h)..close();
    canvas.drawPath(p3, p);
  }

  @override
  bool shouldRepaint(WavyPainter o) => o.color != color;
}
