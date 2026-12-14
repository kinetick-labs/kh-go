// Style-only v2 fixture: the same JSON retains meaningful v1 text fallbacks.
const styleGallery = <String, Object?>{
  'v': 2,
  'accent': 'teal',
  'type': 'stack',
  'style': {'gap': 'L'},
  'children': [
    {
      'type': 'text',
      'text': 'Focus on today',
      'style': {'size': 'display', 'weight': 'bold'},
    },
    {
      'type': 'text',
      'text': 'Focus on today',
      'style': {'size': 'subtitle', 'color': 'teal'},
    },
    {
      'type': 'text',
      'text': '7 of 10 done. Keep it up.',
      'spans': [
        {'text': 'Completed', 'color': 'gray'},
        {'text': '7 / 10', 'weight': 'semibold', 'mono': true, 'background': 'green'},
        {'text': ', keep it up.', 'color': 'green'},
      ],
    },
    {
      'type': 'row',
      'style': {
        'columns': [1, 1],
        'gap': 'M',
      },
      'children': [
        {
          'type': 'stack',
          'style': {'card': 'tinted', 'padding': 'M', 'background': 'teal'},
          'children': [
            {
              'type': 'metric',
              'label': 'Focus this week',
              'value': '12.4 h',
              'caption': 'Up 2.1 h from last week',
              'style': {'size': 'title', 'weight': 'semibold', 'color': 'teal'},
            },
          ],
        },
        {
          'type': 'stack',
          'style': {'card': 'outlined', 'padding': 'M'},
          'children': [
            {
              'type': 'metric',
              'label': 'Completion rate',
              'value': '70%',
              'style': {'size': 'title', 'align': 'end'},
            },
          ],
        },
      ],
    },
    {
      'type': 'stack',
      'style': {'card': 'surface', 'padding': 'L', 'gap': 'S', 'dividers': true},
      'children': [
        {
          'type': 'text',
          'text': 'Next goal',
          'style': {'weight': 'medium'},
        },
        {
          'type': 'text',
          'text': 'Write down one clear small goal and leave enough time to finish it.',
          'style': {'size': 'body', 'maxLines': 2},
        },
        {
          'type': 'text',
          'text': 'Empty space is part of the plan too',
          'style': {'size': 'caption', 'italic': true, 'underline': true, 'align': 'center'},
        },
      ],
    },
    {
      'type': 'text',
      'text': 'Completed old plans',
      'style': {'strike': true, 'color': 'gray'},
    },
    {
      'type': 'text',
      'text': 'focus.week = 12.4',
      'style': {'size': 'mono', 'color': 'indigo'},
    },
    {
      'type': 'actions',
      'items': [
        {'label': 'Copy summary', 'icon': 'summary', 'action': 'copy'},
        {'label': 'View full plan', 'action': 'details'},
      ],
    },
  ],
};
