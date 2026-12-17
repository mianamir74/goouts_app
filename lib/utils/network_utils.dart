import 'package:cloud_functions/cloud_functions.dart';

/// Shared network resilience helpers used across all Cloud Functions calls.
///
/// Every `httpsCallable(...)` call in this app should pass [kCallableOptions]
/// (as the named `options:` parameter) so a hung connection fails fast
/// instead of hanging the UI forever, and callers of state-changing
/// functions (payments, bookings, claims) should go through [callWithRetry]
/// so a transient network blip doesn't surface as a hard failure to the user.
///
/// Fixed 17 Dec 2026: HttpsCallableOptions no longer has a const constructor,
/// so this is a plain `final` now, not `const`. The stray self-import that
/// used to be on this line was removed too.
final HttpsCallableOptions kCallableOptions = HttpsCallableOptions(
  timeout: const Duration(seconds: 15),
);

/// Retries a Cloud Functions call with exponential backoff on transient
/// errors (network drop, function cold-start deadline, service briefly
/// unavailable). Does NOT retry on errors that mean the request itself was
/// rejected (permission-denied, invalid-argument, failed-precondition,
/// already-exists, etc.) since retrying those just repeats the same failure.
Future<HttpsCallableResult<T>> callWithRetry<T>(
  HttpsCallable callable,
  dynamic data, {
  int maxAttempts = 3,
}) async {
  const retryableCodes = {
    'unavailable',
    'deadline-exceeded',
    'internal',
    'cancelled',
    'resource-exhausted',
  };
  var attempt = 0;
  while (true) {
    attempt++;
    try {
      return await callable.call<T>(data);
    } on FirebaseFunctionsException catch (e) {
      final retryable = retryableCodes.contains(e.code.toLowerCase());
      if (!retryable || attempt >= maxAttempts) rethrow;
      await Future.delayed(Duration(milliseconds: 400 * (1 << (attempt - 1))));
    }
  }
}
