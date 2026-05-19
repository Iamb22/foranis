import 'package:flutter/material.dart';

// ── Colors ────────────────────────────────
const Color kBackground    = Color(0xFFFDE8C8);
const Color kOrange        = Color(0xFFF5A623);
const Color kBlueText      = Color(0xFF3D6EBF);
const Color kHint          = Color(0xFFBFA980);
// ── Doctor palette ────────────────────────
// Recolored to match the PARENT's warm orange palette so both pages look
// consistent. Only these 3 values changed; every doctor screen uses these
// named tokens, so the whole doctor UI recolors automatically with zero
// logic or layout changes. To revert, restore the original teal values:
//   kDoctorPrimary 0xFF2E7D8C, kDoctorLight 0xFFE0F4F7, kDoctorAccent 0xFF48A999
const Color kDoctorPrimary = Color(0xFFF5A623); // == kOrange
const Color kDoctorLight   = Color(0xFFFDE8C8); // == kBackground
const Color kDoctorAccent  = Color(0xFFE89610); // deeper orange for accents

// ── Input decoration ──────────────────────
InputDecoration kInputDecoration(String hint,
    {Widget? prefixIcon, Widget? suffixIcon, String? errorText}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: kHint, fontSize: 16),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    errorText: errorText,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: errorText != null ? const BorderSide(color: Colors.redAccent, width: 1.5) : BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kOrange, width: 1.5)),
    errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Colors.redAccent, width: 1.5)),
    focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Colors.redAccent, width: 1.5)),
  );
}

bool isValidEmail(String email) =>
    RegExp(r'^[\w\.-]+@[\w\.-]+\.\w{2,}$').hasMatch(email);

// ── Question bank ─────────────────────────
const List<Map<String, String>> kAllQuestions = [
  {'q': 'Do you like playing with other kids? 🧒',          'cat': 'Social'},
  {'q': 'Do you look at people when they talk to you? 👀',  'cat': 'Social'},
  {'q': 'Do you smile back when someone smiles at you? 😊', 'cat': 'Social'},
  {'q': 'Do you call your friends to play? 📞',             'cat': 'Social'},
  {'q': 'Do you understand when someone is sad? 😢',        'cat': 'Social'},
  {'q': 'Do you share your toys with others? 🧸',           'cat': 'Social'},
  {'q': 'Do you like talking to new kids? 🗣️',             'cat': 'Social'},
  {'q': 'Do you enjoy group games? 🎮',                     'cat': 'Social'},
  {'q': 'Do you answer when someone calls your name? 📣',   'cat': 'Social'},
  {'q': 'Do you ask others to join you? 🤝',                'cat': 'Social'},
  {'q': 'Do you like hugging people? 🤗',                   'cat': 'Social'},
  {'q': 'Do you understand jokes? 😄',                      'cat': 'Social'},
  {'q': 'Do you look at faces when talking? 👤',            'cat': 'Social'},
  {'q': 'Do you tell others how you feel? 💬',              'cat': 'Social'},
  {'q': 'Do you notice when someone is angry? 😠',          'cat': 'Social'},
  {'q': 'Do you like making friends? 👫',                   'cat': 'Social'},
  {'q': 'Do you play pretend with others? 🎭',              'cat': 'Social'},
  {'q': 'Do you follow conversations easily? 💭',           'cat': 'Social'},
  {'q': 'Do you like being with people? 👨‍👩‍👧',              'cat': 'Social'},
  {'q': 'Do you wave back when someone waves at you? 👋',   'cat': 'Social'},
  {'q': 'Do you like animals? 🐶',                          'cat': 'Social'},
  {'q': 'Do you like giving gifts to friends? 🎁',          'cat': 'Social'},
  {'q': 'Do you speak in full sentences? 🗨️',              'cat': 'Language'},
  {'q': 'Do you understand what others say? 👂',            'cat': 'Language'},
  {'q': 'Do you repeat words again and again? 🔁',          'cat': 'Language'},
  {'q': 'Do you ask questions? ❓',                         'cat': 'Language'},
  {'q': 'Do you tell stories? 📖',                          'cat': 'Language'},
  {'q': 'Do you use your hands when talking? 🙌',           'cat': 'Language'},
  {'q': 'Do you understand simple instructions? 📋',        'cat': 'Language'},
  {'q': 'Do you like talking a lot? 💬',                    'cat': 'Language'},
  {'q': 'Do you mix up words? 🔀',                          'cat': 'Language'},
  {'q': 'Do you answer questions clearly? ✅',              'cat': 'Language'},
  {'q': 'Do you ask questions about how things work? ⚙️',  'cat': 'Language'},
  {'q': 'Do you like doing the same thing again and again? 🔁', 'cat': 'Repetitive'},
  {'q': 'Do you flap your hands? 🙌',                       'cat': 'Repetitive'},
  {'q': 'Do you rock your body? 🪨',                        'cat': 'Repetitive'},
  {'q': 'Do you like lining up toys? 🧩',                   'cat': 'Repetitive'},
  {'q': 'Do you get upset if things change? 😤',            'cat': 'Repetitive'},
  {'q': 'Do you watch the same video many times? 📺',       'cat': 'Repetitive'},
  {'q': 'Do you repeat the same game? 🎲',                  'cat': 'Repetitive'},
  {'q': 'Do you spin objects? 🌀',                          'cat': 'Repetitive'},
  {'q': 'Do you feel scared in new places? 😨',             'cat': 'Emotional'},
  {'q': 'Do you get upset easily? 😢',                      'cat': 'Emotional'},
  {'q': 'Do you cry when things change? 😭',                'cat': 'Emotional'},
  {'q': 'Do you feel nervous around people? 😰',            'cat': 'Emotional'},
  {'q': 'Do you get angry quickly? 😡',                     'cat': 'Emotional'},
  {'q': 'Do you calm down fast? 😌',                        'cat': 'Emotional'},
  {'q': 'Do you feel worried often? 😟',                    'cat': 'Emotional'},
  {'q': 'Do you have strong reactions? ⚡',                 'cat': 'Emotional'},
  {'q': 'Do loud sounds bother you? 🔔',                    'cat': 'Sensory'},
  {'q': 'Do you like bright lights? 💡',                    'cat': 'Sensory'},
  {'q': 'Do you avoid certain clothes? 👕',                 'cat': 'Sensory'},
  {'q': 'Do you like touching things? ✋',                  'cat': 'Sensory'},
  {'q': 'Do you enjoy spinning? 🌀',                        'cat': 'Sensory'},
  {'q': 'Do you eat different foods? 🍎',                   'cat': 'Sensory'},
  {'q': 'Do you dress yourself? 👗',                        'cat': 'Sensory'},
  {'q': 'Do you wash your hands alone? 🙌',                 'cat': 'Sensory'},
];

const List<String> kAnswerLabels = ['Never', 'Sometimes', 'Often', 'Always'];
const List<String> kAnswerEmojis = ['😶', '🙂', '😊', '🌟'];
const List<Color> kAnswerColors  = [
  Color(0xFFFF6B6B), Color(0xFFFFD93D), Color(0xFF6BCB77), Color(0xFF4D96FF),
];

// ── i18n ─────────────────────────────────
final ValueNotifier<String> appLanguage = ValueNotifier('English');

String tr(String key) =>
    _strings[appLanguage.value]?[key] ?? _strings['English']![key] ?? key;

const Map<String, Map<String, String>> _strings = {
  'English': {
    'settings': 'Settings', 'language': 'Language',
    'set_pin': 'Set Pin code', 'change_pin': 'Change Pin',
    'child_mode': 'Child mode', 'add_child': 'Add child',
    'disconnect': 'Disconnect', 'search_doctors': 'Search doctors...',
    'chat_with_doctor': 'Chat with doctor',
    'no_child_for_child_mode': 'Please add a child first to enter child mode.',
  },
  'Arabic': {
    'settings': 'الإعدادات', 'language': 'اللغة',
    'set_pin': 'تعيين رمز PIN', 'change_pin': 'تغيير PIN',
    'child_mode': 'وضع الطفل', 'add_child': 'إضافة طفل',
    'disconnect': 'تسجيل الخروج', 'search_doctors': 'ابحث عن أطباء...',
    'chat_with_doctor': 'محادثة مع الطبيب',
    'no_child_for_child_mode': 'يرجى إضافة طفل أولاً للدخول إلى وضع الطفل.',
  },
  'French': {
    'settings': 'Paramètres', 'language': 'Langue',
    'set_pin': 'Définir le code PIN', 'change_pin': 'Changer le PIN',
    'child_mode': 'Mode enfant', 'add_child': 'Ajouter un enfant',
    'disconnect': 'Déconnecter', 'search_doctors': 'Rechercher des médecins...',
    'chat_with_doctor': 'Discuter avec le médecin',
    'no_child_for_child_mode': 'Veuillez d\'abord ajouter un enfant pour accéder au mode enfant.',
  },
};
