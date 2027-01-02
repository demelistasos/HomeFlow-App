// Μία λίστα για μέλη και πρόσωπα (lib/data/persons.dart)
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/data/persons.dart';

void main() {
  test('το μέλος παίρνει το όνομα που υπάρχει ήδη στις κινήσεις', () {
    final n = memberNames({'a': 'ΝΙΚΟΣ', 'b': 'Μαρία Παπά', 'c': 'Ελένη'}, ['Νίκος', 'Μαρία', 'Γιαγιά'], {});
    expect(n, {'a': 'Νίκος', 'b': 'Μαρία', 'c': 'Ελένη'});
    expect(allPersons(n, ['Νίκος', 'Μαρία', 'Γιαγιά']), ['Νίκος', 'Μαρία', 'Ελένη', 'Γιαγιά']);
  });
  test('αν δεν είναι σίγουρο ποιος είναι, δεν μαντεύει', () {
    expect(memberNames({'a': 'Νίκος Α', 'b': 'Νίκος Β'}, ['Νίκος'], {}), {'a': 'Νίκος Α', 'b': 'Νίκος Β'});
    expect(memberNames({'a': 'Νίκος'}, ['Νίκος Α', 'Νίκος Β'], {}), {'a': 'Νίκος'});
    expect(memberNames({'a': 'Νίκος', 'b': 'Νίκος Β'}, ['Νίκος'], {}), {'a': 'Νίκος', 'b': 'Νίκος Β'});
  });
  test('η αλλαγή ονόματος πάει παντού όπου γράφεται, και μόνο εκεί', () {
    final d = {'transactions': [{'person': 'Γιοργος', 'note': 'Γιοργος'}, {'person': 'Μαρία'}], 'accounts': [{'moves': [{'person': 'Γιοργος'}]}]};
    renamePerson(d, 'Γιοργος', 'Γιώργος');
    expect(d, {'transactions': [{'person': 'Γιώργος', 'note': 'Γιοργος'}, {'person': 'Μαρία'}], 'accounts': [{'moves': [{'person': 'Γιώργος'}]}]});
  });
  test('ισχύει ό,τι όρισε ο admin', () {
    expect(memberNames({'a': 'Μπαμπάς'}, ['Νίκος'], {'a': 'Νίκος'}), {'a': 'Νίκος'});
  });
}
