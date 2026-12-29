import 'package:kh_app/l10n/l10n.dart';
import 'package:kh_app/ui/phone/phone_skill_script_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final words = ScriptStepText(lookupL10n(AppLocale.en), appLabels: {'com.example.map': '地图'});

  test('steps read as plain words, with parameters as slots', () {
    expect(words.describe({'do': 'open', 'app': 'com.example.map'}), ('Open 地图', null));
    expect(words.describe({'do': 'open', 'app': 'com.example.other'}).$1, 'Open com.example.other');
    expect(
      words.describe({
        'do': 'type',
        'on': {'text': '搜索', 'role': 'input'},
        'text': {'parameter': 'query'},
        'submit': true,
        'expect': {
          'exists': {'text': '综合', 'role': 'tab'},
        },
      }),
      ('Type 〔query〕 into “搜索” and submit', 'Then: “综合” appears'),
    );
    expect(words.describe({'do': 'type', 'text': '例会'}).$1, 'Type “例会”');
    expect(
      words.describe({
        'do': 'tap',
        'on': {'text': '以后再说'},
        'optional': true,
      }).$1,
      'Tap “以后再说” (if present)',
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
        'text': '路线',
        'in': {'text': '科技园店', 'view_id': 'com.example.map:id/row'},
      }),
      '“路线” in “科技园店”',
    );
    expect(words.target({'desc': '关闭', 'role': 'button', 'index': 0}), '“关闭” #1');
    expect(words.target({'view_id': 'com.example:id/x'}), 'a control');
  });

  test('waits, collections and combined conditions', () {
    expect(
      words.describe({
        'do': 'wait',
        'until': {
          'gone': {'text': '加载中'},
        },
      }).$1,
      'Wait until “加载中” disappears',
    );
    expect(
      words.describe({
        'do': 'collect',
        'on': {'role': 'list'},
        'until': '结束',
      }).$1,
      'Collect the items in list until “结束” appears',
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
            'exists': {'text': '订单'},
          },
          {
            'any': [
              {
                'exists': {'text': '已支付'},
              },
              {'changed': true},
            ],
          },
        ],
      }),
      '“订单” appears and (“已支付” appears or the screen changes)',
    );
    expect(
      words.condition({
        'any': [
          {
            'exists': {'text': '已保存'},
          },
          {'changed': true},
        ],
      }),
      '“已保存” appears or the screen changes',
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
      '地图 is open and text field shows 〔title〕',
    );
  });
}
