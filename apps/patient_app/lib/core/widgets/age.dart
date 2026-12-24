/// The oldest age the app and the database accept (create_profile, patients).
const maxAge = 120;

/// The typed age, or null when it is empty or outside 0–120.
int? parseAge(String text) {
  final age = int.tryParse(text.trim());
  return age == null || age < 0 || age > maxAge ? null : age;
}
