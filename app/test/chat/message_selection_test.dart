// Selection read-aloud does not hand credentials to speech: remove the part of the selection that belongs to a secret, and treat it as the whole message.

import 'package:dsh_app/ui/chat/widgets/message_selection.dart';
import 'package:flutter_test/flutter_test.dart';

const _message = 'Try connecting to postgres://admin:hunter2secret@db.example.com:5432/app and test';

void main() {
  test('a selection inside an address password says nothing', () {
    expect(speakableSelection('hunter2', _message), '');
  });

  test('a selection cut through a password keeps only the words around it', () {
    expect(speakableSelection('Connect postgres://admin:hunter', _message), 'Connect to postgres://admin:');
    expect(speakableSelection('2secret@db.example.com', _message), '@db.example.com');
  });

  test('two passwords: each is cut from the selection as it was', () {
    const two = 'postgres://a:abcsecretxyz@db1.example.com postgres://a:qwerty12345@db2.example.com';
    expect(speakableSelection('etxyz@db1.example.com postgres://a:qwerty', two), '@db1.example.com postgres://a:');
  });

  test('a selection without credentials is read as it is', () {
    expect(speakableSelection('Try', _message), 'Try');
    expect(speakableSelection('test', _message), 'test');
  });
}
