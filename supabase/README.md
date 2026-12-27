# Η βάση των λογαριασμών (Supabase)

- `migrations/`: πίνακες και κανόνες. Ό,τι είναι εδώ έχει περάσει και στο project NIKOnomy.
- `tests/access_test.sql`: ποιος βλέπει και αλλάζει τι.

Τοπικά, με Docker και [Supabase CLI](https://supabase.com/docs/guides/local-development):

```
supabase start
supabase test db
CLOUD_LOCAL_KEY=<PUBLISHABLE_KEY> flutter test test/cloud_local_test.dart
```

Η εφαρμογή δείχνει τους λογαριασμούς μόνο με `flutter run --dart-define=CLOUD=true`, μέχρι να είναι έτοιμος ο συγχρονισμός.
