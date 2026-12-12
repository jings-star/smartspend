class Validators {
static String? name(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Please enter your name';
  if (v.length < 2) return 'Name is too short';
  if (v.length > 50) return 'Name is too long (max 50 characters)';
  final letters = RegExp(r'^\p{L}+(?: \p{L}+)*$', unicode: true);
  if (!letters.hasMatch(v)) {
    return 'Use letters only (no numbers or symbols)';
  }
  return null;
}

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email';
    }
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailPattern.hasMatch(value.trim())) {
      return 'Please enter a valid email';
    }
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    return null;
  }

static const int minPasswordLength = 8;

static String? newPassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Please create a password';
  if (v.length < minPasswordLength) {
    return 'Use at least $minPasswordLength characters';
  }
  if (!RegExp(r'[a-z]').hasMatch(v)) return 'Add a lowercase letter';
  if (!RegExp(r'[A-Z]').hasMatch(v)) return 'Add an uppercase letter';
  if (!RegExp(r'[0-9]').hasMatch(v)) return 'Add a digit';
  if (!RegExp(r'[^A-Za-z0-9]').hasMatch(v)) return 'Add a special character';
  return null;
}

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) {
      return 'Please repeat your password';
    }
    if (value != original) {
      return 'Passwords do not match';
    }
    return null;
  }
}
