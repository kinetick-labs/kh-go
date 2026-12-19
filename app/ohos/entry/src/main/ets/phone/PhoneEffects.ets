import type { systemShare } from '@kit.ShareKit';
import common from '@ohos.app.ability.common';
import Want from '@ohos.app.ability.Want';
import notificationManager from '@ohos.notificationManager';
import settings from '@ohos.settings';
import pasteboard from '@ohos.pasteboard';
import call from '@ohos.telephony.call';
import calendarManager from '@ohos.calendarManager';
import { loadShareKit } from '../plugins/HmsKits';
import { PhoneReminders, PhoneReminderDenied, PhoneReminderRefused } from './PhoneReminders';

export class PhoneEffectDenied extends Error {
  code: string;
  constructor(code: string, message: string) { super(message); this.code = code; }
}

export interface PhoneEffectResult {
  status: string;
  effect: string;
  evidence: string;
  dispatched: boolean;
  code: string;
  message: string;
}

function outcome(status: string, dispatched: boolean, code: string, message: string,
  effect: string = 'none', evidence: string = 'unknown'): PhoneEffectResult {
  return { status, effect, evidence, dispatched, code, message };
}

function text(args: Map<string, Object>, key: string): string {
  const value = args.get(key);
  return typeof value === 'string' ? value.trim() : '';
}

function rawText(args: Map<string, Object>, key: string): string {
  const value = args.get(key);
  return typeof value === 'string' ? value : '';
}

function required(args: Map<string, Object>, key: string): string {
  const value = args.get(key);
  if (typeof value !== 'string' || value.trim() === '') throw new PhoneEffectDenied('invalid_arguments', `Missing ${key}.`);
  return value;
}

function unsupported(message: string): never { throw new PhoneEffectDenied('unsupported', message); }

// Validate the calendar fields before Date parsing; Date.parse alone normalizes
// invalid days such as February 30. Local date-times use the phone's time zone.
function timestamp(value: string): number {
  const match = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,9}))?)?(Z|[+-]\d{2}:\d{2})?$/.exec(value);
  if (!match) throw new PhoneEffectDenied('invalid_arguments', 'Invalid schedule time format.');
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const leap = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
  const days: number[] = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  const zone = match[8] || '';
  if (month < 1 || month > 12 || day < 1 || day > days[month - 1] ||
    Number(match[4]) > 23 || Number(match[5]) > 59 || Number(match[6] || '0') > 59 ||
    (zone.length > 1 && (Number(zone.substring(1, 3)) > 18 || Number(zone.substring(4)) > 59 ||
      (Number(zone.substring(1, 3)) === 18 && Number(zone.substring(4)) !== 0)))) {
    throw new PhoneEffectDenied('invalid_arguments', 'Schedule time is out of range.');
  }
  const result = Date.parse(value.replace(' ', 'T'));
  if (!Number.isFinite(result)) throw new PhoneEffectDenied('invalid_arguments', 'Schedule time could not be parsed.');
  return result;
}

// Bare dates are phone-local civil dates, never Date.parse's UTC date-only form.
function calendarTimestamp(value: string): number {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return timestamp(value);
  const result = timestamp(value + 'T00:00');
  const date = new Date(result);
  if (date.getFullYear() !== Number(value.substring(0, 4)) ||
    date.getMonth() + 1 !== Number(value.substring(5, 7)) || date.getDate() !== Number(value.substring(8, 10))) {
    throw new PhoneEffectDenied('invalid_arguments', 'The schedule date does not exist in the phone\'s time zone.');
  }
  return result;
}

function localDayStart(value: number): number {
  const date = new Date(value);
  date.setHours(0, 0, 0, 0);
  return date.getTime();
}

function nextLocalDay(value: number): number {
  const date = new Date(localDayStart(value));
  date.setDate(date.getDate() + 1);
  return date.getTime();
}

// The caller validates the Android-compatible schema, owns the Ability lifetime,
// and supplies a synchronous native permit check. This class never owns a queue,
// retries an effect, reads the clipboard, or interprets UI launch as completion.
export class PhoneEffects {
  private context: common.UIAbilityContext;
  private static notificationSequence: number = 0;
  constructor(context: common.UIAbilityContext) { this.context = context; }

  async execute(tool: string, args: Map<string, Object>, beforeEffect: () => void): Promise<PhoneEffectResult> {
    let dispatched = false;
    const dispatch = (): void => { beforeEffect(); dispatched = true; };
    try {
      if (tool === 'mcp__phone__open') {
        if (args.get('background') === true) unsupported('HarmonyOS does not support opening the background screen.');
        const app = text(args, 'app');
        const url = text(args, 'url');
        if ((app === '') === (url === '')) throw new PhoneEffectDenied('invalid_arguments', 'Exactly one of app and url must be provided.');
        if (url !== '') {
          dispatch();
          await this.context.openLink(url);
        } else {
          if (!/^[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+$/.test(app)) unsupported('Please provide the app package name; the app display name can\'t be reliably parsed.');
          const want: Want = { bundleName: app, action: 'ohos.want.action.home', entities: ['entity.system.home'] };
          dispatch();
          await this.context.startAbility(want);
        }
        return outcome('succeeded', true, 'opened_ui', 'Requested to open the target screen; the operation in it was not confirmed complete.', 'opened_ui', 'opened_ui');
      }
      if (tool === 'mcp__phone__notify') {
        const title = required(args, 'title');
        const body = required(args, 'text');
        if (!await notificationManager.isNotificationEnabled()) throw new PhoneEffectDenied('permission_denied', 'Please allow notifications in the system first.');
        const slotType = notificationManager.SlotType.SERVICE_INFORMATION;
        const slot = await notificationManager.getSlot(slotType);
        if (slot && (slot.enabled === false || slot.notificationLevel === notificationManager.SlotLevel.LEVEL_NONE)) {
          throw new PhoneEffectDenied('permission_denied', 'Service notification channel closed.');
        }
        PhoneEffects.notificationSequence = (PhoneEffects.notificationSequence % 2147483646) + 1;
        const request: notificationManager.NotificationRequest = {
          id: PhoneEffects.notificationSequence,
          label: `dsh-phone:${Date.now()}:${PhoneEffects.notificationSequence}`,
          notificationSlotType: slotType,
          content: { notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
            normal: { title, text: body } }
        };
        // publish creates a missing slot itself; no pre-permit addSlot mutation.
        dispatch();
        await notificationManager.publish(request);
        return outcome('succeeded', true, 'notification_published', 'Notification posted; user has not been confirmed to see it.', 'notification_published');
      }
      if (tool === 'mcp__phone__clipboard') {
        if (args.get('get') === true) {
          if (args.has('set')) throw new PhoneEffectDenied('invalid_arguments', 'Cannot read and write the clipboard at the same time.');
          unsupported('HarmonyOS phone tools do not read the clipboard.');
        }
        const value = args.get('set');
        if (typeof value !== 'string') throw new PhoneEffectDenied('invalid_arguments', 'A set string is required.');
        const data = pasteboard.createPlainTextData(value);
        const board = pasteboard.getSystemPasteboard();
        dispatch();
        await board.setData(data);
        return outcome('succeeded', true, 'clipboard_written', 'Text written to clipboard.', 'clipboard_written');
      }
      if (tool === 'mcp__phone__handoff') unsupported('Handing back waiting and continuing must be handled by the current native owner.');
      if (tool !== 'mcp__phone__intent') unsupported('Unimplemented phone tool.');
      const kind = required(args, 'kind').trim();
      if (kind === 'alarm' || kind === 'timer') {
        await PhoneReminders.schedule(this.context, args, dispatch);
        return outcome('succeeded', true, 'reminder_scheduled', 'The system has accepted the reminder; the system will remind you at the scheduled time, which does not mean the engine task will run automatically.', 'reminder_scheduled');
      } else if (kind === 'dial') {
        const number = required(args, 'number').trim();
        if (!/^\+?[0-9][0-9 ()-]{1,30}$/.test(number)) throw new PhoneEffectDenied('invalid_arguments', 'Phone number format is invalid; service codes are not supported.');
        const phoneNumber = number.replace(/ /g, '');
        dispatch();
        await call.makeCall(this.context, phoneNumber);
      } else if (kind === 'share') {
        const content = required(args, 'text');
        if (text(args, 'app') !== '') unsupported('The public share sheet cannot force a target app.');
        const kit = await loadShareKit();
        const data = kit.createData({ utd: 'general.plain-text', content });
        const controller = kit.createController(data);
        const options: systemShare.ShareControllerOptions = { selectionMode: kit.single, previewMode: kit.preview };
        dispatch();
        await controller.show(this.context, options);
      } else if (kind === 'calendar') {
        const title = required(args, 'title');
        const begin = required(args, 'begin').trim();
        const allDayValue: Object | undefined = args.get('all_day');
        const allDay = typeof allDayValue === 'boolean' ? allDayValue : /^\d{4}-\d{2}-\d{2}$/.test(begin);
        const beginTime = calendarTimestamp(begin);
        const endText = text(args, 'end');
        const exclusiveEnd = endText === '' ? (allDay ? nextLocalDay(beginTime) : beginTime + 3600000) : calendarTimestamp(endText);
        if (exclusiveEnd < beginTime) throw new PhoneEffectDenied('invalid_arguments', 'Schedule ends before it starts.');
        if (allDay && exclusiveEnd === beginTime) {
          throw new PhoneEffectDenied('invalid_arguments', 'The end of an all-day event must be later than the start.');
        }
        // Calendar Kit expands an all-day endTime to 24:00 of its own date.
        // The wire end is exclusive: midnight therefore belongs to the previous day.
        // editEvent uses the phone time zone and does not accept Event.timeZone.
        const startTime = allDay ? localDayStart(beginTime) : beginTime;
        const endTime = allDay ? exclusiveEnd - 1 : exclusiveEnd;
        const event: calendarManager.Event = { type: calendarManager.EventType.NORMAL, title, startTime, endTime,
          isAllDay: allDay, description: rawText(args, 'description'), location: { location: rawText(args, 'location') } };
        const calendar = calendarManager.getCalendarManager(this.context);
        dispatch();
        const id = await calendar.editEvent(event);
        if (id < 0) return outcome('cancelled', true, 'user_cancelled', 'User canceled event creation.');
        if (!(id > 0)) return outcome('unknown', true, 'unknown', 'The calendar UI did not return a valid result.');
      } else if (kind === 'settings') {
        const page = required(args, 'page').trim();
        if (page === 'mobile_network') {
          dispatch();
          settings.openMobileNetworkSettingsPage(this.context);
        } else if (page === 'display') {
          dispatch();
          settings.openDisplaySettingsPage(this.context);
        } else if (page === 'sound') {
          dispatch();
          settings.openSoundSettingsPage(this.context);
        } else if (page === 'nfc') {
          dispatch();
          settings.openNfcSettingsPage(this.context);
        } else if (page === 'app_notifications') {
          const app = required(args, 'app').trim();
          if (app !== this.context.abilityInfo.bundleName) unsupported('The public notification settings interface only supports this app and cannot replace the target app.');
          dispatch();
          await notificationManager.openNotificationSettings(this.context);
        } else {
          unsupported('This settings page has no verified synonymous public system mapping yet.');
        }
      } else if (kind === 'navigate') {
        if (text(args, 'map') !== '') unsupported('The public navigation picker cannot force a specific map app.');
        const lat = args.get('lat');
        const lng = args.get('lng');
        if (lat === undefined && lng === undefined) unsupported('A plain-text destination can\'t be reliably converted into route-planning coordinates.');
        if (typeof lat !== 'number' || typeof lng !== 'number' || !Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
          throw new PhoneEffectDenied('invalid_arguments', 'Valid GCJ-02 latitude and longitude are required.');
        }
        const mode = text(args, 'mode') || 'drive';
        const modes: string[] = ['drive', 'walk', 'ride', 'transit'];
        const vehicleType = modes.indexOf(mode);
        if (vehicleType < 0) throw new PhoneEffectDenied('invalid_arguments', 'Invalid travel mode.');
        const params: Record<string, Object> = { 'sceneType': 1, 'destinationLatitude': lat, 'destinationLongitude': lng,
          'destinationName': text(args, 'destination'), 'vehicleType': vehicleType };
        let panelError = false;
        const callback: common.AbilityStartCallback = { onError: (_code: number, _name: string, _message: string): void => { panelError = true; } };
        dispatch();
        await this.context.startAbilityByType('navigation', params, callback);
        if (panelError) return outcome('unknown', true, 'sdk_failed', 'The navigation selector did not confirm that it opened.');
      } else {
        unsupported(`HarmonyOS does not yet implement an equivalent public system transaction for ${kind}.`);
      }
      return outcome('succeeded', true, 'opened_ui', 'The system UI was opened, but the target transaction was not confirmed complete.', 'opened_ui', 'opened_ui');
    } catch (error) {
      if (error instanceof PhoneReminderRefused) return outcome('failed', true, 'reminder_refused', error.message);
      if (dispatched) return outcome('unknown', true, 'sdk_failed', 'The system call did not return a reliable result; confirm the actual state and do not retry automatically.');
      if (error instanceof PhoneEffectDenied || error instanceof PhoneReminderDenied) {
        const status = error.code === 'cancelled' ? 'cancelled' : error.code === 'deadline_expired' ? 'timed_out' : 'failed';
        return outcome(status, false, error.code, error.message);
      }
      return outcome('failed', false, 'preparation_failed', 'System action preparation failed; nothing was dispatched.');
    }
  }
}
