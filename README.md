# N.I.K.O.nomy

Πρώην HomeFlow. Σε κείμενα και καταστήματα: NIKOnomy.

Όλα τα οικονομικά ενός ατόμου ή μιας οικογένειας σε τάξη: κινήσεις, πάγια, ενοίκια, οφειλές, εφορία, αυτοκίνητα, χωράφια, μηνιαίες συνόψεις (PDF) και Excel.

Ένα app για όλες τις συσκευές, γραμμένο σε Flutter:

| Συσκευή | Κατάσταση |
|---|---|
| Windows | έτοιμο · ενημερώνεται μόνο του |
| Android | έτοιμο · APK από τις εκδόσεις |
| iPhone / iPad | χτίζεται και ανοίγει σε προσομοιωτή · για κανονική συσκευή χρειάζεται λογαριασμός Apple |
| Mac | χτίζεται και ανοίγει · δοκιμαστικό, δεν είναι ακόμα στις εκδόσεις |

Τα δεδομένα μένουν μόνο στη συσκευή σας (`homeflow-data.json` και αντίγραφα ασφαλείας). Δεν ανεβαίνουν πουθενά.

## Για τον προγραμματιστή
- `flutter test`: έλεγχοι, μαζί με σύγκριση αριθμών με την παλιά έκδοση σε ψεύτικα δεδομένα (`test/parity/fixture.json`)
- Κάθε αλλαγή στο `main` περνάει από ελέγχους. Νέα έκδοση 0.2.N βγαίνει μόνο όταν ζητηθεί: Actions → «Έκδοση» → Run workflow, ή ετικέτα `release-*` (`.github/workflows/release.yml`)
- Android για άλλους: `flutter build apk --release --dart-define=CHANNEL=link` (APK με σύνδεσμο) ή `flutter build appbundle --release --dart-define=CHANNEL=play` (Google Play). Θέλουν το κανονικό κλειδί στο `android/key.properties` και δεν κοιτάνε το GitHub για νέα έκδοση
- Mac, iPhone και iPad: κάθε αλλαγή στο `main` χτίζεται και ανοίγει σε Mac του GitHub. Η εφαρμογή του Mac και οι εικόνες από τους προσομοιωτές μένουν 7 μέρες στο Actions → «Apple» → Artifacts (`.github/workflows/apple.yml`)
