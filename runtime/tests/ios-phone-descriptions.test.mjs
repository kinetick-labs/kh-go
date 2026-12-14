import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { iosToolDescription } from '../ios/phone/descriptions.mjs';

test('every shared phone schema has explicit iOS instructions', () => {
  const catalog = JSON.parse(readFileSync(new URL('../ios/phone/catalog.json', import.meta.url)));
  for (const tool of catalog) assert.match(iosToolDescription(tool.name), /iOS/);
  assert.throws(() => iosToolDescription('future-android-tool'), /Missing iOS description/);
});

test('iOS instructions distinguish OCR, unavailable input and native approvals', () => {
  assert.match(iosToolDescription('screen'), /OCR.*not an interactive element tree/);
  assert.match(iosToolDescription('screen'), /does not have background:true/);
  assert.match(iosToolDescription('tap'), /task authorization/);
  assert.match(iosToolDescription('screen'), /no longer shows a popup or pulls back to KH Go/);
  assert.match(iosToolDescription('tap'), /input unavailable.*enhancement already enabled.*new XCTest observation/);
  assert.match(iosToolDescription('tap'), /only asks the user to enable it when it is not enabled/);
  assert.match(iosToolDescription('collect'), /not purely read-only/);
  assert.match(iosToolDescription('intent'), /does not support alarm, timer/);
  assert.match(iosToolDescription('handoff'), /restoring picture-in-picture.*does not equal approval/);
});
