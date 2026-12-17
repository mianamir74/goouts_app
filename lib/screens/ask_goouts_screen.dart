import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../utils/network_utils.dart';

/// Ask GoOuts — wallet Q&A chat.
///
/// This screen only ever calls the askWalletAi Cloud Function, which is
/// read-only (see functions/wallet_assistant.js): it cannot place an order,
/// spend money, or change any setting. It answers questions about the
/// signed-in user's own wallet and cashback history only.
class AskGoOutsScreen extends StatefulWidget {
  const AskGoOutsScreen({super.key});

  @override
  State<AskGoOutsScreen> createState() => _AskGoOutsScreenState();
}

class _ChatMessage {
  final String text;
  final bool fromUser;
  _ChatMessage(this.text, this.fromUser);
}

class _AskGoOutsScreenState extends State<AskGoOutsScreen> {
  static const Color _primary = Color(0xFF0392CA);
  static const Color _dark = Color(0xFF0D1B3E);
  static const Color _bg = Color(0xFFF0F4F8);

  final _fn = FirebaseFunctions.instanceFor(region: 'europe-west1');
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [
    _ChatMessage(
      "Hi, I'm Ask GoOuts. Ask me things like \"how much did I earn this "
      "month?\" or \"where do I spend the most?\" — I can only answer from "
      "your own wallet history, and I can't place orders or spend anything.",
      false,
    ),
  ];
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _ctrl.text.trim();
    if (question.isEmpty || _sending) return;

    setState(() {
      _messages.add(_ChatMessage(question, true));
      _sending = true;
      _ctrl.clear();
    });
    _scrollToEnd();

    try {
      final result = await _fn
          .httpsCallable('askWalletAi', options: kCallableOptions)
          .call({'question': question});
      final reply = (result.data is Map)
          ? (result.data['reply'] as String? ?? '')
          : '';
      setState(() {
        _messages.add(_ChatMessage(
          reply.isNotEmpty
              ? reply
              : "I couldn't find that in your transaction history.",
          false,
        ));
      });
    } on FirebaseFunctionsException catch (e) {
      setState(() {
        _messages.add(_ChatMessage(
          e.code == 'resource-exhausted'
              ? (e.message ?? "You've reached today's question limit.")
              : "I couldn't check that right now. Try again in a moment.",
          false,
        ));
      });
    } catch (_) {
      setState(() {
        _messages.add(_ChatMessage(
          "I couldn't check that right now. Try again in a moment.",
          false,
        ));
      });
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _dark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 12,
              backgroundColor: Color(0xFFFEA32E),
            ),
            const SizedBox(width: 8),
            Text('Ask GoOuts', style: GoogleFonts.inter(fontSize: 16)),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_sending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_sending && index == _messages.length) {
                    return _bubble('Thinking…', false, muted: true);
                  }
                  final m = _messages[index];
                  return _bubble(m.text, m.fromUser);
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        enabled: !_sending,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Ask about your wallet or cashback',
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                      color: _primary,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        shape: const CircleBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(String text, bool fromUser, {bool muted = false}) {
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: fromUser ? _primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(fromUser ? 14 : 2),
            bottomRight: Radius.circular(fromUser ? 2 : 14),
          ),
        ),
        child: Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: fromUser
                ? Colors.white
                : (muted ? Colors.black45 : _dark),
          ),
        ),
      ),
    );
  }
}
