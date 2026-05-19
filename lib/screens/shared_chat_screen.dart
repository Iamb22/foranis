// screens/shared_chat_screen.dart
//
// Production chat UI. Pairs with the fixed firebase_service.dart.
//
// ── WHAT CHANGED & WHY ───────────────────────────────────────────────────────
// Delivery (the actual bug) is fixed in firebase_service.dart. This file makes
// the UI production-grade:
//
//  • DEDUPE: messages keyed by doc id; a rebuild can never show duplicates
//    even if a metadata-change snapshot re-emits the same doc.
//  • STABLE ORDER: list sorted by (time, id); bubbles never "jump".
//  • AUTO-SCROLL: jumpTo bottom on first load; afterwards only auto-scrolls
//    if the user was already near the bottom (don't interrupt reading).
//  • ALIGNMENT: sent = right + colored, received = left + white; consistent
//    corner radii, grouped bubbles for same-sender bursts, day dividers.
//  • LIFECYCLE: re-subscribes on app resume (Doze kills the socket on real
//    devices); guarded against setState-after-dispose.
//  • markRead only on genuinely new incoming messages (no snapshot loop).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/constants.dart';
import '../models/models.dart';
import '../services/firebase_service.dart';

class SharedChatScreen extends StatefulWidget {
  final String doctorEmail;
  final String parentEmail;
  final String myEmail;
  final String myName;
  final String otherName;
  final String childName;
  final bool isDoctor;

  const SharedChatScreen({
    super.key,
    required this.doctorEmail,
    required this.parentEmail,
    required this.myEmail,
    required this.myName,
    required this.otherName,
    required this.childName,
    required this.isDoctor,
  });

  @override
  State<SharedChatScreen> createState() => _SharedChatScreenState();
}

class _SharedChatScreenState extends State<SharedChatScreen>
    with WidgetsBindingObserver {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  StreamSubscription<List<ChatMessage>>? _msgsSub;
  StreamSubscription<bool>? _typingSub;

  final Map<String, ChatMessage> _byId = {};
  List<ChatMessage> _msgs = [];

  bool _otherTyping = false;
  bool _sending = false;
  bool _firstLoad = true;
  bool _disposed = false;
  Timer? _typingClearTimer;

  Color get _myColor => widget.isDoctor ? kDoctorPrimary : kOrange;
  Color get _theirColor => widget.isDoctor ? kOrange : kDoctorPrimary;
  String get _otherEmail =>
      widget.isDoctor ? widget.parentEmail : widget.doctorEmail;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscribe();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resubscribe();
  }

  void _subscribe() {
    _msgsSub = FirebaseService
        .messagesStream(widget.doctorEmail, widget.parentEmail)
        .listen(
      _onMessages,
      onError: (e) {
        debugPrint('[Chat] message stream error: $e — reconnect in 2s');
        Future.delayed(const Duration(seconds: 2), _resubscribe);
      },
      cancelOnError: false,
    );

    _typingSub = FirebaseService
        .typingStream(widget.doctorEmail, widget.parentEmail, _otherEmail)
        .listen(
      (typing) {
        if (mounted && !_disposed) setState(() => _otherTyping = typing);
      },
      onError: (e) => debugPrint('[Chat] typing stream error: $e'),
      cancelOnError: false,
    );

    FirebaseService.markRead(
        widget.doctorEmail, widget.parentEmail, widget.myEmail);
  }

  void _resubscribe() {
    if (_disposed) return;
    _msgsSub?.cancel();
    _typingSub?.cancel();
    _subscribe();
  }

  void _onMessages(List<ChatMessage> incoming) {
    if (!mounted || _disposed) return;

    final hasNewIncoming = incoming.any((m) =>
        m.senderEmail != widget.myEmail &&
        !m.read &&
        !_byId.containsKey(m.id));

    for (final m in incoming) {
      _byId[m.id] = m;
    }
    final merged = _byId.values.toList()
      ..sort((a, b) {
        final c = a.time.compareTo(b.time);
        return c != 0 ? c : a.id.compareTo(b.id);
      });

    final wasNearBottom = _isNearBottom();
    setState(() => _msgs = merged);

    if (_firstLoad) {
      _firstLoad = false;
      _jumpToBottom();
    } else if (wasNearBottom) {
      _animateToBottom();
    }

    if (hasNewIncoming) {
      FirebaseService.markRead(
          widget.doctorEmail, widget.parentEmail, widget.myEmail);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _msgsSub?.cancel();
    _typingSub?.cancel();
    _typingClearTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    FirebaseService.setTyping(
        widget.doctorEmail, widget.parentEmail, widget.myEmail, false);
    super.dispose();
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    return _scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 120;
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients && !_disposed) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  void _animateToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients || _disposed) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
      Future.delayed(const Duration(milliseconds: 220), () {
        if (_scrollCtrl.hasClients && !_disposed) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    });
  }

  void _onTyping(String text) {
    FirebaseService.setTyping(widget.doctorEmail, widget.parentEmail,
        widget.myEmail, text.isNotEmpty);
    _typingClearTimer?.cancel();
    if (text.isNotEmpty) {
      _typingClearTimer = Timer(const Duration(seconds: 3), () {
        if (!_disposed) {
          FirebaseService.setTyping(widget.doctorEmail,
              widget.parentEmail, widget.myEmail, false);
        }
      });
    }
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _msgCtrl.clear();
    _typingClearTimer?.cancel();
    try {
      await FirebaseService.setTyping(
          widget.doctorEmail, widget.parentEmail, widget.myEmail, false);
      await FirebaseService.sendMessage(
        dEmail: widget.doctorEmail,
        pEmail: widget.parentEmail,
        senderEmail: widget.myEmail,
        text: text,
      );
    } catch (e) {
      debugPrint('[Chat] send error: $e');
      if (mounted && !_disposed) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Couldn\'t send. Check your connection.'),
          duration: Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted && !_disposed) setState(() => _sending = false);
    }
    _animateToBottom();
  }

  String _fmtTime(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  bool _showDayDivider(int i) {
    if (i == 0) return true;
    final a = _msgs[i - 1].time, b = _msgs[i].time;
    return a.year != b.year || a.month != b.month || a.day != b.day;
  }

  String _dayLabel(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${t.day}/${t.month}/${t.year}';
  }

  bool _isGrouped(int i) {
    if (i == 0) return false;
    if (_showDayDivider(i)) return false;
    return _msgs[i - 1].senderEmail == _msgs[i].senderEmail &&
        _msgs[i].time.difference(_msgs[i - 1].time).inMinutes < 2;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        backgroundColor: _myColor,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.white24,
            child: Text(
              widget.otherName.isNotEmpty
                  ? widget.otherName[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.otherName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.bold)),
                Text(
                  _otherTyping ? 'typing…' : 'Re: ${widget.childName}',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withOpacity(0.85),
                      fontStyle: _otherTyping
                          ? FontStyle.italic
                          : FontStyle.normal),
                ),
              ],
            ),
          ),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: _msgs.isEmpty && !_otherTyping
              ? _emptyState()
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                  itemCount: _msgs.length + (_otherTyping ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (_otherTyping && i == _msgs.length) {
                      return Padding(
                        padding:
                            const EdgeInsets.only(top: 2, bottom: 8),
                        child: _TypingBubble(color: _theirColor),
                      );
                    }
                    final msg = _msgs[i];
                    final isMe = msg.senderEmail == widget.myEmail;
                    final grouped = _isGrouped(i);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_showDayDivider(i))
                          _DayDivider(label: _dayLabel(msg.time)),
                        Padding(
                          padding: EdgeInsets.only(
                              top: grouped ? 2 : 8, bottom: 1),
                          child: _Bubble(
                            text: msg.text,
                            time: _fmtTime(msg.time),
                            isMe: isMe,
                            read: msg.read,
                            grouped: grouped,
                            myColor: _myColor,
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
        _InputBar(
          controller: _msgCtrl,
          accentColor: _myColor,
          onTyping: _onTyping,
          onSend: _send,
          sending: _sending,
        ),
      ]),
    );
  }

  Widget _emptyState() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: _myColor.withOpacity(0.1),
                shape: BoxShape.circle),
            child: Icon(Icons.chat_bubble_outline,
                size: 40, color: _myColor),
          ),
          const SizedBox(height: 16),
          Text('Say hello to ${widget.otherName}',
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 15,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text('Messages are delivered in real time',
              style:
                  TextStyle(color: Colors.grey.shade400, fontSize: 12)),
        ]),
      );
}

class _Bubble extends StatelessWidget {
  final String text;
  final String time;
  final bool isMe;
  final bool read;
  final bool grouped;
  final Color myColor;

  const _Bubble({
    required this.text,
    required this.time,
    required this.isMe,
    required this.read,
    required this.grouped,
    required this.myColor,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topLeft: Radius.circular(isMe ? 18 : (grouped ? 18 : 4)),
      topRight: Radius.circular(isMe ? (grouped ? 18 : 4) : 18),
      bottomLeft: const Radius.circular(18),
      bottomRight: const Radius.circular(18),
    );
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.76),
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
        decoration: BoxDecoration(
          color: isMe ? myColor : Colors.white,
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 4,
                offset: const Offset(0, 1)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TextStyle(
                  color: isMe ? Colors.white : Colors.black87,
                  fontSize: 14.5,
                  height: 1.35),
            ),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(time,
                  style: TextStyle(
                      fontSize: 10,
                      color: isMe
                          ? Colors.white.withOpacity(0.75)
                          : Colors.black38)),
              if (isMe) ...[
                const SizedBox(width: 4),
                Icon(read ? Icons.done_all : Icons.done,
                    size: 13,
                    color: read
                        ? Colors.lightBlueAccent.shade100
                        : Colors.white.withOpacity(0.75)),
              ],
            ]),
          ],
        ),
      ),
    );
  }
}

class _DayDivider extends StatelessWidget {
  final String label;
  const _DayDivider({required this.label});
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.06),
              borderRadius: BorderRadius.circular(20)),
          child: Text(label,
              style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ),
      );
}

class _TypingBubble extends StatefulWidget {
  final Color color;
  const _TypingBubble({required this.color});
  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with TickerProviderStateMixin {
  late final List<AnimationController> _ctrls;
  late final List<Animation<double>> _anims;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(3, (i) {
      final c = AnimationController(
          vsync: this, duration: const Duration(milliseconds: 520));
      Future.delayed(Duration(milliseconds: i * 160),
          () => mounted ? c.repeat(reverse: true) : null);
      return c;
    });
    _anims = _ctrls
        .map((c) =>
            CurvedAnimation(parent: c, curve: Curves.easeInOut))
        .toList();
  }

  @override
  void dispose() {
    for (final c in _ctrls) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4)
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              3,
              (i) => AnimatedBuilder(
                animation: _anims[i],
                builder: (_, __) => Container(
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                      color: widget.color
                          .withOpacity(0.3 + _anims[i].value * 0.7),
                      shape: BoxShape.circle),
                  transform: Matrix4.translationValues(
                      0, -4 * _anims[i].value, 0),
                ),
              ),
            ),
          ),
        ),
      );
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final Color accentColor;
  final ValueChanged<String> onTyping;
  final VoidCallback onSend;
  final bool sending;
  const _InputBar({
    required this.controller,
    required this.accentColor,
    required this.onTyping,
    required this.onSend,
    required this.sending,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, -1))
            ],
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxHeight: 120),
                  child: TextField(
                    controller: controller,
                    onChanged: onTyping,
                    onSubmitted: (_) => onSend(),
                    minLines: 1,
                    maxLines: null,
                    textCapitalization:
                        TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: 'Message…',
                      hintStyle: const TextStyle(color: kHint),
                      filled: true,
                      fillColor: const Color(0xFFF0F2F5),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(24),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: sending ? null : onSend,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle),
                  child: sending
                      ? const Padding(
                          padding: EdgeInsets.all(13),
                          child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2))
                      : const Icon(Icons.send_rounded,
                          color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
        ),
      );
}
