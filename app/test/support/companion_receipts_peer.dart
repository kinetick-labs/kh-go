import 'package:dsh_client/dsh_client.dart';

import 'companion_notes_peer.dart';

const receiptSpokenExample =
    'Wait until the computer is on; organize these four tickets I selected under ‘Hangzhou travel’ into date, item, and amount; '
    'Before eight tonight, create a new ‘Travel expenses.xlsx’ in this folder; do not touch the originals. I’ll go eat first.';

/// Controlled App HTTP observations; these values are not a Host FS run.
final receiptsCapability = <String, Object?>{
  ...notesCapability,
  'kinds': ['host.notes_to_todo', 'host.compare_drafts', 'host.receipts_to_sheet'],
  'receiptInputs': {
    'formats': ['md', 'txt', 'pdf'],
    'maxFiles': 4,
    'maxBytes': 4194304,
    'maxPdfPages': 5,
    'workbookBytes': 262144,
  },
};

List<MemoryRow> receiptInputs() => [
  for (var i = 0; i < 4; i++)
    {
      'v': 1,
      'hostStoreId': 'original-store',
      'sourceRef': 'original-receipt-$i',
      'displayName': ['交通.txt', '住宿.md', '车票.pdf', '扫描件.pdf'][i],
      'version': 'original-version-$i',
      'size': 1024,
      'mediaType': ['text/plain', 'text/markdown', 'application/pdf', 'application/pdf'][i],
    },
];

const receiptOutput = <String, Object?>{
  'v': 1,
  'hostStoreId': 'original-store',
  'folderRef': 'selected-output',
  'displayPath': '/本人选的输出',
};

MemoryRow receiptAgreement({List<MemoryRow>? inputs, String name = '差旅小表.xlsx'}) => {
  'args': {
    'inputs': [
      for (final input in inputs ?? receiptInputs()) {'sourceRef': input['sourceRef'], 'version': input['version']},
    ],
    'outputDirRef': receiptOutput['folderRef'],
    'outputName': name,
    'writeMode': 'createNew',
  },
  'deadlineAtMs': null,
  'afterExit': 'continue',
  'allowQueue': true,
};
