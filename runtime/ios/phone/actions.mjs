const unsupported = message => Object.assign(new Error(message), { code: 'ERR_IOS_PHONE_UNSUPPORTED' });
const invalid = message => Object.assign(new Error(message), { code: 'ERR_IOS_PHONE_ARGUMENTS' });
const text = (value, name, max = 8192) => {
  if (typeof value !== 'string' || value.length === 0 || Buffer.byteLength(value) > max || value.includes('\0')) {
    throw invalid(`${name} 必须是非空文字，且不能超过 ${max} 个 UTF-8 字节。`);
  }
  return value;
};
const optional = (value, name, max) => value === undefined ? undefined : text(value, name, max);
const number = value => {
  const result = text(value, 'number', 100);
  if (!/^[+\d ()-]+$/.test(result) || !/\d/.test(result)) throw invalid('"Phone numbers may contain only digits, +, spaces, parentheses, and hyphens; service codes are not supported."');
  return result;
};

// Catalog schemas remain byte-identical to Android. This is the smaller iOS execution set.
export function actionFor(name, args) {
  switch (name) {
    case 'open': {
      if (args.background === true) throw unsupported('"iOS has no background screen."');
      if (args.app !== undefined) return runner('open', { app: text(args.app, 'app', 256) });
      const value = text(args.url, 'url', 2048);
      let url;
      try { url = new URL(value); } catch { throw invalid('"url is not a valid URL."'); }
      if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password) {
        throw unsupported('"iOS open supports only HTTP/HTTPS links without embedded credentials; use the corresponding intent for dialing or sharing."');
      }
      return { kind: 'open', url: url.href };
    }
    case 'notify': return { kind: 'notify', title: text(args.title, 'title', 256), text: text(args.text, 'text') };
    case 'clipboard': {
      if (typeof args.set === 'string' && args.get !== true) {
        if (Buffer.byteLength(args.set) > 8192 || args.set.includes('\0')) throw invalid('"Clipboard text is too long or contains null bytes."');
        return { kind: 'clipboard-set', text: args.set };
      }
      if (args.get === true && args.set === undefined) return { kind: 'clipboard-get' };
      throw invalid('"clipboard must specify exactly one of set or get:true."');
    }
    case 'intent': {
      switch (args.kind) {
        case 'calendar': return { kind: 'calendar', title: text(args.title, 'title', 256),
          begin: text(args.begin, 'begin', 100), end: optional(args.end, 'end', 100),
          allDay: args.all_day, location: optional(args.location, 'location', 1024),
          description: optional(args.description, 'description') };
        case 'dial': return { kind: 'dial', number: number(args.number) };
        case 'sms_draft': return { kind: 'sms-draft', number: args.number === undefined ? undefined : number(args.number), text: text(args.text, 'text') };
        case 'share': {
          if (args.app !== undefined) throw unsupported('"For iOS sharing, the user chooses the target in the system share sheet; it cannot be specified by Android app name."');
          return { kind: 'share', text: text(args.text, 'text') };
        }
        case 'settings': {
          if (args.page !== 'home' || args.app !== undefined) throw unsupported('"iOS supports only settings(page:”home”) to open DSH Go’s own settings; it cannot open other system settings pages or other app settings."');
          return { kind: 'settings' };
        }
        case 'navigate': {
          if (args.lat !== undefined || args.lng !== undefined) throw unsupported('"Coordinates in the catalog use GCJ-02 semantics and cannot be used directly as Apple Maps coordinates; on iOS, use a destination address or place name instead."');
          if (args.map !== undefined) throw unsupported('"This iOS implementation uses Apple Maps and does not accept amap/baidu selections from the Android catalog."');
          const mode = args.mode ?? 'drive';
          if (!['drive', 'walk', 'transit'].includes(mode)) throw unsupported('"iOS currently supports drive, walk, and transit; ride is not yet supported."');
          return { kind: 'navigate', destination: text(args.destination, 'destination', 1024), mode };
        }
        default: throw unsupported('"This iOS implementation does not provide system alarms or timers; you can use calendar to open the event editor saved by the user."');
      }
    }
    case 'handoff': return { kind: 'runner-handoff', text: text(args.reason, 'reason', 1024) };
    case 'apps': case 'screen': case 'collect': case 'tap': case 'type': case 'scroll': case 'key': case 'tap_xy':
      if (args.background === true) throw unsupported('"iOS has no background screen."');
      return runner(name, args);
    default: throw unsupported(`iOS 没有 ${name} 这个工具。`);
  }
}

// Driving other apps goes through the phone runner (app/ios/PhoneRunner), which checks these
// again: a password field, say, is refused there, where the screen can be seen.
function runner(method, args) {
  const params = JSON.stringify(args);
  if (Buffer.byteLength(params) > 16384) throw invalid('"Parameter is too long."');
  return { kind: 'runner-call', method, params };
}
