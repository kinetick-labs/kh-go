import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/phone/phone_skill_script_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final words = ScriptStepText(lookupL10n(const Locale('zh')), appLabels: {'com.example.map': 'Map'});

  test('steps read as plain words, with parameters as slots', () {
    expect(words.describe({'do': 'open', 'app': 'com.example.map'}), ('Open map', null));
    expect(words.describe({'do': 'open', 'app': 'com.example.other'}).$1, 'Open com.example.other');
    expect(
      words.describe({
        'do': 'type',
        'on': {'text': 'Search', 'role': 'input'},
        'text': {'parameter': 'query'},
        'submit': true,
        'expect': {
          'exists': {'text': 'General', 'role': 'tab'},
        },
      }),
      ('Enter 〔query〕 in "Search"  and submit', 'Should see:  "Comprehensive"  appears'),
    );
    expect(words.describe({'do': 'type', 'text': 'Meeting'}).$1, 'Enter "Regular meeting"');
    expect(
      words.describe({
        'do': 'tap',
        'on': {'text': 'Later'},
        'optional': true,
      }).$1,
      'Tap "Maybe Later" (do it if present)',
    );
    expect(
      words.describe({
        'do': 'tap',
        'on': {'role': 'button'},
        'long': true,
      }).$1,
      'Long-press button',
    );
    expect(words.describe({'do': 'scroll', 'dir': 'up'}).$1, 'Swipe up');
    expect(words.describe({'do': 'key', 'key': 'back'}).$1, 'Press back');
    expect(words.describe({'do': 'read'}).$1, 'Read the screen');
  });

  test('targets keep their container and position', () {
    expect(
      words.target({
        'text': 'Route',
        'in': {'text': 'Science Park Store', 'view_id': 'com.example.map:id/row'},
      }),
      '"Route" in "Science Park Store"',
    );
    expect(words.target({'desc': 'Close', 'role': 'button', 'index': 0}), 'The 1st "Close" ');
    expect(words.target({'view_id': 'com.example:id/x'}), 'Some control');
  });

  test('waits, collections and combined conditions', () {
    expect(
      words.describe({
        'do': 'wait',
        'until': {
          'gone': {'text': 'Loading'},
        },
      }).$1,
      'Wait until "Loading"  disappears',
    );
    expect(
      words.describe({
        'do': 'collect',
        'on': {'role': 'list'},
        'until': 'End',
      }).$1,
      'Collect the list contents until "End"  appears',
    );
    expect(
      words.describe({
        'do': 'collect',
        'on': {'role': 'list'},
        'max_pages': 3,
        'until': '  ',
      }).$1,
      'Collect the content in the list, up to 3 pages',
    );
    expect(
      words.describe({
        'do': 'scroll',
        'dir': 'down',
        'on': {'role': 'list'},
      }).$1,
      'Scroll down in the list',
    );
    expect(
      words.condition({
        'all': [
          {
            'exists': {'text': 'Order'},
          },
          {
            'any': [
              {
                'exists': {'text': 'Paid'},
              },
              {'changed': true},
            ],
          },
        ],
      }),
      '"Order" appears and ("Paid" appears or the interface changes)',
    );
    expect(
      words.condition({
        'any': [
          {
            'exists': {'text': 'Saved'},
          },
          {'changed': true},
        ],
      }),
      '"Saved" appears or the UI changes',
    );
    expect(
      words.condition({
        'all': [
          {'app': 'com.example.map'},
          {
            'text_equals': {
              'on': {'role': 'input'},
              'text': {'parameter': 'title'},
            },
          },
        ],
      }),
      'Enter the map and the input box shows 〔title〕',
    );
  });
}
