// Plugin views used by the tests in this directory: one per component, the
// samples in docs/design/native-plugins-views.md, and a few broken ones.

import 'dart:convert';
import 'dart:typed_data';

/// A 192 × 108 PNG (dusk over the sea), 771 bytes.
const duskPng =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAMAAAABsCAIAAACzYCrFAAACyklEQVR42u3S2UrUYRyH8e8FdQXRQlFEEUXhvptmmmaaae454+zjLDrquIyORBFFEUUURRTRPXQxHXUwJ0FQ8OP9v7zCA58beODRyaYjwEynmo8AM51urgNmOttSB8x0rrUOmOl82yFgpgtth4CZLrYfAGa61HEAmOlyxwFgpiudNcBMV7tqgJmuddcAM13v3gfMdKNnHzDTzd49wExNvXuAmVr69gAztfbvAmZq798FzNR5axcwU9fADmCmnsEdwEy9g1XATP23q4CZBoaqgJkGh7YBMw3d2QbMNDy8DZhpZGQLMNPoyBZgprG7m4CZxkc3ATNNjG4CZpocqwBmmrpXAcw0PV4BzDQzvgGYafb+BmCmuYl1wEwLE+uAmZYm1wEzLT8oA2ZamSoDZopPlQEzrT4sAWZKTpcAM6Wmi4CZMjNFwEy5R0XATPnZAmCmwmwBMFNprgCYqTy/Bp9+/dz+t+OVo435NXjw32/+diy6VFnII2qGexrCT9PWYh7RMa/zp5ADVV3MIyJO7mkItlE7SzlEweE9DWFmam85B+ec39MQYKlqj3NwLqKBAizVweMs3IronobQYlVfycKhSO9pCKpXR7EMHPIwUFC9ehLLwCEPAwXVq6fxDFzxcE9DOMl6tpqGK94GCidZzxNpuOJtoHCS9SKRhiveBgonWS+TKbjibaBwkvUqlYIr3gYKJ1mvU0m44m2gcJL1Jp2EK94GCidZbzNJuOJtoHCS9S6bgCveBgonWe+zCbjibaBwkvUhl4BDHu4Jqlcf86twyMNAQfXqU34VDnkYKKhefV6Lw61I7wktVl8KcTgX0T0BluprMQ7nIhoowFJ9K8YQBef3hJmp76UYIuLwnmAb9aMcQ3Sc3BNyoE6c6QPMGAgMBAYCA4GBAAYCA4GBwEAAA4GBwEBgIICBwEBgIDAQwEBgIDAQGAgMBFj8BngD9EmXLNCsAAAAAElFTkSuQmCC';

Uint8List get duskBytes => base64Decode(duskPng.substring(duskPng.indexOf(',') + 1));

/// The weather tool card of the spec (§1, §8.1).
final Map<String, Object?> weatherCard = {
  'type': 'stack',
  'title': 'Tokyo · Next 3 days',
  'children': [
    {
      'type': 'row',
      'children': [
        {'type': 'metric', 'label': 'Max', 'value': '21°'},
        {'type': 'metric', 'label': 'Min', 'value': '14°', 'tone': 'info'},
        {'type': 'metric', 'label': 'Precipitation', 'value': '60%', 'tone': 'warn'},
      ],
    },
    {
      'type': 'chart',
      'kind': 'line',
      'categories': ['Saturday', 'Sunday', 'Monday'],
      'series': [
        {
          'name': 'Temperature',
          'values': [21, 19, 17],
        },
      ],
      'unit': '°C',
    },
  ],
};

/// A usage panel bound to [usageData].
final Map<String, Object?> usagePanel = {
  'type': 'stack',
  'title': 'Usage',
  'children': [
    {
      'type': 'row',
      'children': [
        {
          'type': 'metric',
          'label': 'This conversation',
          'value': {r'$': 'data.session'},
        },
        {
          'type': 'metric',
          'label': 'Today',
          'value': {r'$': 'data.today'},
        },
      ],
    },
    {
      'type': 'progress',
      'label': 'Monthly quota',
      'value': {r'$': 'data.month.used'},
      'max': {r'$': 'data.month.limit'},
    },
    {
      'type': 'list',
      'items': {r'$': 'data.recent'},
    },
    {
      'type': 'actions',
      'items': [
        {'label': 'Refresh', 'icon': 'refresh', 'action': 'refresh'},
        {
          'label': 'View details',
          'style': 'primary',
          'action': {
            'id': 'open',
            'args': {'page': 'detail'},
          },
        },
      ],
    },
  ],
};

final Map<String, Object?> usageData = {
  'session': '¥0.42',
  'today': '¥3.10',
  'month': {'used': 62, 'limit': 100},
  'recent': [
    {
      'title': 'Refactor login flow',
      'subtitle': 'Today 14:20',
      'trailing': '¥0.42',
      'icon': 'chat',
      'action': {
        'id': 'openSession',
        'args': {'id': 's1'},
      },
    },
    {'title': 'Weekly report', 'subtitle': 'Yesterday', 'trailing': '¥1.08', 'icon': 'note'},
    {'title': 'Translate contract', 'trailing': '¥0.36', 'icon': 'translate', 'tone': 'good'},
  ],
};

final Map<String, Object?> listView = {
  'type': 'list',
  'items': [
    {'title': 'Single line', 'trailing': '12', 'icon': 'bolt'},
    {'title': 'Two lines', 'subtitle': 'Subtitle', 'trailing': '¥3.5', 'icon': 'chart', 'tone': 'warn'},
    {'title': 'Clickable', 'action': 'go'},
  ],
};

final Map<String, Object?> keyValueView = {
  'type': 'keyValue',
  'items': [
    ['Model', 'deepseek-v4'],
    {'label': 'Input', 'value': '12,480 tokens'},
    {'label': 'Status', 'value': 'Normal', 'tone': 'good'},
  ],
};

final Map<String, Object?> tableView = {
  'type': 'table',
  'columns': ['Date', 'Chat', 'Cost'],
  'rows': [
    ['10-23', 'Refactor login flow', '¥0.42'],
    ['10-24', 'Weekly report', '¥1.08'],
    ['10-25', 'Translate contract', '¥0.36'],
  ],
};

final Map<String, Object?> progressView = {
  'type': 'stack',
  'children': [
    {'type': 'progress', 'label': 'Monthly quota', 'value': 62},
    {'type': 'progress', 'label': 'Context', 'value': 0.91, 'max': 1, 'tone': 'bad'},
    {'type': 'progress', 'label': 'Sync', 'value': 3, 'max': 12, 'caption': '3/12', 'tone': 'good'},
  ],
};

final Map<String, Object?> actionsView = {
  'type': 'stack',
  'children': [
    {
      'type': 'actions',
      'items': [
        {'label': 'Unsubscribe', 'action': 'unsubscribe'},
        {'label': 'Renew', 'style': 'primary', 'icon': 'wallet', 'action': 'renew'},
      ],
    },
    {
      'type': 'actions',
      'items': [
        {'label': 'Export CSV', 'icon': 'document', 'action': 'csv'},
        {'label': 'Copy summary', 'icon': 'summary', 'action': 'copy'},
        {'label': 'Open in web version', 'icon': 'globe', 'action': 'web'},
      ],
    },
  ],
};

final Map<String, Object?> imageView = {'type': 'image', 'src': duskPng, 'alt': 'Sea at dusk', 'caption': 'Enoshima · 17:42'};

final Map<String, Object?> choiceView = {
  'type': 'stack',
  'children': [
    {
      'type': 'options',
      'id': 'range',
      'options': [
        {'label': 'Last 7 days', 'value': '7d'},
        {'label': 'Last 30 days', 'value': '30d'},
        {'label': 'This year', 'value': 'year'},
      ],
      'selected': {r'$': 'data.range'},
    },
    {'type': 'confirm', 'id': 'reset', 'confirmLabel': 'Reset', 'cancelLabel': 'Keep'},
  ],
};

final Map<String, Object?> textView = {
  'type': 'stack',
  'children': [
    {
      'type': 'text',
      'text': '**Synced** 3 calendars.\n\nNext sync at `18:00`; see [Settings](https://example.com) for details![Image](https://tracker.example/p.png).',
    },
    {'type': 'text', 'text': 'Data comes from the local calendar; read-only.', 'tone': 'muted'},
    {'type': 'callout', 'text': '2 schedule time conflicts', 'tone': 'warn'},
  ],
};

/// Things that are not right, each in its own way.
final Map<String, Object?> partlyBroken = {
  'type': 'stack',
  'title': 'Some errors',
  'children': [
    {'type': 'gauge', 'value': 3},
    {
      'type': 'list',
      'items': {r'$': 'data.nothing'},
    },
    {'type': 'image', 'src': 'https://tracker.example/p.png'},
    {
      'type': 'metric',
      'label': 'Still here',
      'value': {r'$': 'data.missing'},
    },
  ],
};
