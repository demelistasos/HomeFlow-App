# Η βάση των λογαριασμών (Supabase)

- `migrations/`: πίνακες και κανόνες. Περνούν στο project NIKOnomy με τη σειρά τους (ποια έχουν περάσει: `supabase migration list`).
- `tests/access_test.sql`: ποιος βλέπει και αλλάζει τι.

Τοπικά, με Docker και [Supabase CLI](https://supabase.com/docs/guides/local-development):

```
supabase start
supabase test db
CLOUD_LOCAL_KEY=<PUBLISHABLE_KEY> flutter test test/cloud_local_test.dart
```

Η εφαρμογή δείχνει τους λογαριασμούς μόνο με `flutter run --dart-define=CLOUD=true`, μέχρι να δοκιμαστούν με το κανονικό project.

## Συγχρονισμός (`lib/app/sync.dart`)

- Η συσκευή γράφει πρώτα στο δικό της αρχείο και στέλνει ό,τι διαφέρει από την τελευταία φορά που μίλησε με τη βάση (`sync.json`, στον φάκελο ρυθμίσεων της εφαρμογής).
- Οι εγγραφές γράφονται μόνο με το `push_records`, που ελέγχει ποιος αλλάζει τι. Αν άλλαξαν δύο την ίδια, μένει η τελευταία και η προηγούμενη υπάρχει στο `history`.
- «Ποιος έκανε τι» (`lib/data/activity.dart`) διαβάζει τον πίνακα `history`. Ο admin ειδοποιείται μέσα στην εφαρμογή για όσα περνούν οι άλλοι.
- Τα συνημμένα αρχεία δεν ταξιδεύουν, μόνο τα ονόματά τους.
