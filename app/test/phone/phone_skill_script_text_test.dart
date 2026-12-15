import 'package:dsh_app/l10n/l10n.dart';
import 'package:dsh_app/ui/phone/phone_skill_script_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final words = ScriptStepText(lookupL10n(const Locale('en')), appLabels: {'com.example.map': 'Map'});

  test('steps read as plain words, with parameters as slots', () {
    expect(words.describe({'do': 'open', 'app': 'com.example.map'}), ('Open Map', null));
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
      ('Type 〔query〕 into “Search” and submit', 'Then: “General” appears'),
    );
    expect(words.describe({'do': 'type', 'text': 'Meeting'}).$1, 'Type “Meeting”');
    expect(
      words.describe({
        'do': 'tap',
        'on': {'text': 'Later'},
        'optional': true,
      }).$1,
      'Tap “Later” (if present)',
    );
    expect(
      words.describe({
        'do': 'tap',
        'on': {'role': 'button'},
        'long': true,
      }).$1,
      'Long-press button',
    );
    expect(words.describe({'do': 'scroll', 'dir': 'up'}).$1, 'Scroll up');
    expect(words.describe({'do': 'key', 'key': 'back'}).$1, 'Press Back');
    expect(words.describe({'do': 'read'}).$1, 'Read the screen');
  });

  test('targets keep their container and position', () {
    expect(
      words.target({
        'text': 'Route',
        'in': {'text': 'Science Park Store', 'view_id': 'com.example.map:id/row'},
      }),
      '“Route” in “Science Park Store”',
    );
    expect(words.target({'desc': 'Close', 'role': 'button', 'index': 0}), '“Close” #1');
    expect(words.target({'view_id': 'com.example:id/x'}), 'a control');
  });

  test('waits, collections and combined conditions', () {
    expect(
      words.describe({
        'do': 'wait',
        'until': {
          'gone': {'text': 'Loading'},
        },
      }).$1,
      'Wait until “Loading” disappears',
    );
    expect(
      words.describe({
        'do': 'collect',
        'on': {'role': 'list'},
        'until': 'End',
      }).$1,
      'Collect the items in list until “End” appears',
    );
    expect(
      words.describe({
        'do': 'collect',
        'on': {'role': 'list'},
        'max_pages': 3,
        'until': '  ',
      }).$1,
      'Collect the items in list, up to 3 pages',
    );
    expect(
      words.describe({
        'do': 'scroll',
        'dir': 'down',
        'on': {'role': 'list'},
      }).$1,
      'Scroll down in list',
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
      '“Order” appears and (“Paid” appears or the screen changes)',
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
      '“Saved” appears or the screen changes',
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
      'Map is open and text field shows 〔title〕',
    );
  });
}
