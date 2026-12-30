// NIKOnomy · Τι δεχόμαστε για νέο κωδικό και username

const passwordHint = 'Τουλάχιστον 12 χαρακτήρες, με μικρό και κεφαλαίο λατινικό γράμμα και αριθμό.';

/// null: είναι καλός. Μόνο για νέους κωδικούς: με όσους υπάρχουν ήδη η σύνδεση συνεχίζει.
String? newPasswordProblem(String p) {
  if (p.length < 12) return 'Ο κωδικός θέλει τουλάχιστον 12 χαρακτήρες.';
  if (!p.contains(RegExp('[a-z]')) || !p.contains(RegExp('[A-Z]'))) return 'Ο κωδικός θέλει ένα μικρό και ένα κεφαλαίο λατινικό γράμμα.';
  if (!p.contains(RegExp('[0-9]'))) return 'Ο κωδικός θέλει και έναν αριθμό.';
  if (p.split('').toSet().length < 6) return 'Ο κωδικός έχει πολλούς ίδιους χαρακτήρες.'; // π.χ. Aa1Aa1Aa1Aa1
  return null;
}

String? usernameProblem(String u) => RegExp(r'^[a-z][a-z0-9._-]{2,29}$').hasMatch(u.trim().toLowerCase())
    ? null
    : 'Το username θέλει 3 ως 30 λατινικά γράμματα ή αριθμούς, και να αρχίζει από γράμμα. Επιτρέπονται και . _ -';
