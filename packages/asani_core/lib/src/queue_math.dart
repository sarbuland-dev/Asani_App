import 'enums.dart';
import 'models.dart';

/// Patients ahead (ARCHITECTURE.md §4): active numbers lower than mine.
int patientsAhead(List<int> activeNumbers, int myNumber) =>
    activeNumbers.where((n) => n < myNumber).length;

int estimatedWaitMinutes(int ahead, int avgConsultMinutes) => ahead * avgConsultMinutes;

/// D-97: like [estimatedWaitMinutes], but the doctor's breaks add time. [nowMinutes] is minutes since midnight (PKT).
/// A break that starts before the patient would be done (or is running now) pushes the visit back by its length.
int estimatedWaitWithBreaks(int ahead, int avgConsultMinutes, int nowMinutes, List<DayBreak> breaks) {
  var t = nowMinutes;
  final sorted = [...breaks]..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  // Inside a break now: work starts when it ends.
  for (final b in sorted) {
    if (t >= b.startMinutes && t < b.endMinutes) t = b.endMinutes;
  }
  var done = t + ahead * avgConsultMinutes;
  for (final b in sorted) {
    if (b.startMinutes >= t && b.startMinutes < done) done += b.endMinutes - b.startMinutes;
  }
  return done - nowMinutes;
}

/// Decides which queue notification to send now (PRD F-06, N-2..N-4).
///
/// Returns the step to send (or null) and the full set of steps that must be
/// marked as done, so skipped steps are never sent later.
({QueueStep? send, Set<QueueStep> notified}) nextQueueNotification({
  required TokenStatus status,
  required int ahead,
  required Set<QueueStep> alreadyNotified,
  /// D-39: a patient is with the doctor now, so 0 ahead still means "You're next".
  bool someoneWithDoctor = false,
}) {
  QueueStep? current;
  if (status == TokenStatus.called) {
    current = QueueStep.called;
  } else if (status == TokenStatus.booked || status == TokenStatus.arrived) {
    if (ahead >= 1 && ahead <= 3) {
      current = QueueStep.values.firstWhere((s) => s.ahead == ahead);
    } else if (ahead == 0 && someoneWithDoctor) {
      current = QueueStep.values.firstWhere((s) => s.ahead == 1);
    }
  }
  if (current == null || alreadyNotified.contains(current)) {
    return (send: null, notified: alreadyNotified);
  }
  // Mark this step and every earlier (higher "ahead") step as done.
  final updated = {
    ...alreadyNotified,
    ...QueueStep.values.where((s) => s.index <= current!.index),
  };
  return (send: current, notified: updated);
}
