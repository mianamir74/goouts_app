// ─────────────────────────────────────────────────────────────────────────────
//  WelcomeOfferService (30 Nov 2026)
//
//  The live welcome bonus offer, set by GoOuts in the Admin Panel
//  (Signups & Bonus Dashboard > Bonus waves). The server writes it to
//  public_welcome_offer/current; anyone can read it, even before sign up.
//
//  * Intro and Refer a Friend screens show the CURRENT offer from here, so no
//    one is ever shown an amount that is not on offer.
//  * recordSeen() remembers which offer this phone showed. At sign up the app
//    sends it (welcomeOfferSeen) and the server honours it for 30 minutes, so
//    someone who saw £5 just before the wave filled still gets £5.
//  * A member's OWN bonus is never read from here: it is fixed at sign up in
//    welcome_bonus_state/{uid} (see widgets/welcome_bonus_progress.dart).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

class WelcomeOffer {
  final String waveId;
  final String label;
  final double total;
  final List<double> tiers;
  final double referrerReward;
  final int? placesLeft;
  final double minSpend;
  final int expiryDays;
  final bool live; // false = fallback text while loading / offline

  const WelcomeOffer({
    required this.waveId,
    required this.label,
    required this.total,
    required this.tiers,
    required this.referrerReward,
    required this.placesLeft,
    required this.minSpend,
    required this.expiryDays,
    required this.live,
  });

  /// Shown only until the live offer loads. Deliberately vague about amounts.
  static const fallback = WelcomeOffer(
    waveId: '',
    label: 'Welcome bonus',
    total: 0,
    tiers: [],
    referrerReward: 0,
    placesLeft: null,
    minSpend: 5,
    expiryDays: 30,
    live: false,
  );

  factory WelcomeOffer.fromMap(Map<String, dynamic> m) {
    double d(dynamic v, double fb) => v is num ? v.toDouble() : fb;
    final tiers = (m['tiers'] is List)
        ? (m['tiers'] as List).whereType<num>().map((e) => e.toDouble()).toList()
        : <double>[];
    return WelcomeOffer(
      waveId: (m['waveId'] ?? '').toString(),
      label: (m['label'] ?? 'Welcome bonus').toString(),
      total: d(m['total'], tiers.fold(0.0, (a, b) => a + b)),
      tiers: tiers,
      referrerReward: d(m['referrerReward'], 0),
      placesLeft: m['placesLeft'] is num ? (m['placesLeft'] as num).toInt() : null,
      minSpend: d(m['minSpend'], 5),
      expiryDays: m['expiryDays'] is num ? (m['expiryDays'] as num).toInt() : 30,
      live: true,
    );
  }

  /// "£5", "£4.50"
  static String gbp(double v) =>
      v == v.roundToDouble() ? '£${v.toStringAsFixed(0)}' : '£${v.toStringAsFixed(2)}';

  String get totalText => gbp(total);
  String get rewardText => gbp(referrerReward);
  String get minSpendText => gbp(minSpend);

  /// "£1.50, £1.50 and £2"
  String get stepsText {
    final p = tiers.map(gbp).toList();
    if (p.isEmpty) return '';
    if (p.length == 1) return p.first;
    return '${p.sublist(0, p.length - 1).join(', ')} and ${p.last}';
  }

  /// "3,412 places left", or '' when the wave has no limit.
  String get placesText {
    final n = placesLeft;
    if (n == null || n <= 0) return '';
    final s = n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return n == 1 ? '1 place left' : '$s places left';
  }
}

class WelcomeOfferService {
  static const _kWave = 'welcome_offer_seen_wave';
  static const _kAt = 'welcome_offer_seen_at';

  static DocumentReference<Map<String, dynamic>> get _ref =>
      FirebaseFirestore.instance.collection('public_welcome_offer').doc('current');

  /// Live offer. Emits [WelcomeOffer.fallback] first, then the real one.
  static Stream<WelcomeOffer> stream() async* {
    yield WelcomeOffer.fallback;
    yield* _ref.snapshots().map((s) {
      final m = s.data();
      return m == null ? WelcomeOffer.fallback : WelcomeOffer.fromMap(m);
    }).handleError((_) {});
  }

  /// Remember the offer this phone showed (intro screen). Keeps the FIRST
  /// sighting of each wave so reopening the app does not refresh the time.
  static Future<void> recordSeen(WelcomeOffer o) async {
    if (!o.live || o.waveId.isEmpty) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString(_kWave) == o.waveId) return;
      await p.setString(_kWave, o.waveId);
      await p.setInt(_kAt, DateTime.now().millisecondsSinceEpoch);
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(
        e, st, reason: 'welcome_offer_service: unhandled error (was a bare empty catch)',
        fatal: false,
      );
    }
  }

  /// Sent with registration as `welcomeOfferSeen`. The server checks the time
  /// itself and ignores anything older than 30 minutes.
  static Future<Map<String, dynamic>?> seenForSignup() async {
    try {
      final p = await SharedPreferences.getInstance();
      final w = p.getString(_kWave);
      final at = p.getInt(_kAt);
      if (w == null || at == null) return null;
      return {'waveId': w, 'atMs': at};
    } catch (_) {
      return null;
    }
  }
}
