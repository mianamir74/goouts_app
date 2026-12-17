import 'dart:async';
import 'dart:developer' as developer;

/// Shared network retry/backoff helper for GoOuts apps.
///
/// Wraps a network call that already applies its own `.timeout(...)` and
/// retries it with exponential backoff when it times out or throws, so a
/// flaky connection doesn't surface as an immediate failure to the user.
///
/// Does NOT retry on a successful response with a non-2xx status — that is
/// the caller's job to interpret (e.g. a 4xx should not be retried).
Future<T> withRetry<T>(
  Future<T> Function() attempt, {
  int maxAttempts = 3,
  Duration initialDelay = const Duration(milliseconds: 400),
  String name = 'NetworkRetry',
}) async {
  int attemptNumber = 0;
  Duration delay = initialDelay;
  while (true) {
    attemptNumber++;
    try {
      return await attempt();
    } catch (e) {
      final bool isLast = attemptNumber >= maxAttempts;
      developer.log(
        'Attempt $attemptNumber/$maxAttempts failed: $e'
        '${isLast ? ' (giving up)' : ' (retrying in ${delay.inMilliseconds}ms)'}',
        name: name,
      );
      if (isLast) rethrow;
      await Future<void>.delayed(delay);
      delay *= 2;
    }
  }
}
