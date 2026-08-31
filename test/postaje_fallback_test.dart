import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reproduces the parsing splash_bloc does on assets/postaje.txt when the
/// station API is unreachable. If this throws, the app silently ends up with
/// no stations at all and every autocomplete goes blank.
void main() {
  test('assets/postaje.txt parses the way splash_bloc parses it', () {
    final String bytes = File('assets/postaje.txt').readAsStringSync();

    final List array = [];
    bytes.split('\n').forEach((ch) => array.add(ch.split(':')));
    array.removeLast();

    expect(array, isNotEmpty);

    for (int i = 0; i < array.length; i++) {
      final String name = array[i][0].toString().replaceAll('+', ' ');
      expect(name.trim(), isNotEmpty, reason: 'row $i has no name');
      // This is the line that would throw on a stray carriage return.
      final int code = int.parse(array[i][1]);
      expect(code, greaterThan(0));
    }
  });

  test('int.parse tolerates the trailing carriage return of a CRLF file', () {
    expect(int.parse(' 137007\r'), 137007);
  });
}
