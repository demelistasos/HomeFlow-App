import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/pin.dart';

void main() {
  test('PIN: ίδιο αποτέλεσμα με το παλιό HomeFlow (Web Crypto PBKDF2)', () {
    // Υπολογισμένο με το crypto.pbkdf2Sync του Node, όπως το crypto.subtle του παλιού HomeFlow
    expect(pbkdf2Hex('2580', 'ab12cd'), '1b48e78510a5c40d93c3c6cd37bfa9297c9eee3a8c9585a186df574de0420641');
  });
}
