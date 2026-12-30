// NIKOnomy · Ποια στοιχεία ανοίγει ο κάθε λογαριασμός στην ίδια συσκευή
//
// Τα στοιχεία που είχε ήδη η συσκευή ανήκουν σε έναν λογαριασμό. Κάθε άλλος που συνδέεται εδώ ανοίγει
// δικό του, χωριστό φάκελο: ούτε βλέπει ούτε πειράζει τα πρώτα.
import '../data/storage.dart';
import 'cloud.dart';

enum Whose {
  /// Όσα είχε η συσκευή
  device,
  /// Ο χωριστός φάκελος αυτού του λογαριασμού
  own,
  /// Δεν ξέρουμε ακόμα ποιος είναι στην οικογένεια: θέλει ίντερνετ
  unknown,
  /// Λογαριασμός χωρίς οικογένεια, σε συσκευή με στοιχεία: το λέει ο ίδιος
  ask,
}

Whose whoseData(Storage s, Cloud c, String me) {
  final owner = s.owner ?? s.deviceSyncUser;
  if (owner != null) return owner == me ? Whose.device : Whose.own;
  if (s.hasProfile(me)) return Whose.own;
  if (!s.hasDeviceData) return Whose.device;
  final p = c.people;
  // Τα παίρνει μόνο ο διαχειριστής. Ένα απλό μέλος, ό,τι κι αν βλέπει στην οικογένεια, δεν ανοίγει ξένα στοιχεία.
  if (p.me == me) return p.admin ? Whose.device : Whose.own;
  return c.loaded ? Whose.ask : Whose.unknown;
}
