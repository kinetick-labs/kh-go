// Parameter schemas match PhoneToolCatalog.kt; permissions never change this list.
const field = (type, description) => ({ type, description });
const str = description => field('string', description);
const integer = description => field('integer', description);
const number = description => field('number', description);
const boolean = description => field('boolean', description);
const enumeration = (values, description) => ({ type: 'string', enum: values, description });
const schema = (properties, required = []) => ({ type: 'object', properties,
  ...(required.length ? { required } : {}), additionalProperties: false });

export const phoneCatalog = Object.freeze([
  { name: 'mcp__phone__open', description: '"Open an app or link (choose either app or url). HarmonyOS only supports public foreground system capabilities; background screens or screenshots are not supported. Apps that cannot be resolved will clearly report an error."',
    parameters: schema({ app: str('"Package name or app name"'), url: str('"URL or deep link"'), background: boolean('"Open on a background screen"') }) },
  { name: 'mcp__phone__intent', description: '"Use public system capabilities to handle tasks (transactions that open an interface still require the user to confirm in the other app’s interface); if it can be done, don’t tap through the interface. Fields by kind:"' +
      '"alarm(hour,minute,days?,message?), timer(seconds,message?), calendar(title,begin,end?,all_day?,location?,description?),"' +
      '"dial(number), sms_draft(number?,text), share(text,app?), navigate(destination|lat+lng,mode?,map?), settings(page,app?)."' +
      '"HarmonyOS only uses implemented public system mappings; alarms and timers are reminded by the system agent, with no promise of wake-up or a running engine; unsupported transactions clearly report errors, and opening an interface does not mean the transaction is complete."',
    parameters: schema({
      kind: enumeration(['alarm', 'timer', 'calendar', 'dial', 'sms_draft', 'share', 'navigate', 'settings'], '"Transaction type"'),
      hour: integer('"Hour 0–23"'), minute: integer('"Minute 0–59"'),
      days: { type: 'array', items: { type: 'integer' }, description: '"Repeating weekdays, 1=Monday … 7=Sunday; omit to ring only once"' },
      seconds: integer('"Seconds 1–86400"'), message: str('"Alarm / timer label"'), title: str('"Calendar title"'),
      begin: str('"Start, e.g. 2026-10-24T19:00 (phone time zone); for all-day write 2026-10-24"'),
      end: str('"End; omit = 1 hour after start; for all-day events omit = only that day"'), all_day: boolean('"All day"'), location: str('"Location"'),
      description: str('"Notes"'), number: str('"Phone number"'), text: str('"Text content"'),
      app: str('"Target app for sharing (omit to show the share sheet); for settings:app_notifications, which app"'),
      destination: str('"Destination name or address"'), lat: number('"Latitude GCJ-02"'), lng: number('"Longitude GCJ-02"'),
      mode: enumeration(['drive', 'transit', 'walk', 'ride'], '"Travel mode, default drive"'),
      map: enumeration(['amap', 'baidu'], '"Map, default Amap first then Baidu"'),
      page: enumeration(['home', 'wifi', 'bluetooth', 'mobile_network', 'airplane', 'display', 'sound', 'battery',
        'location', 'date', 'language', 'storage', 'nfc', 'app_notifications'], '"Settings page; app_notifications also requires app"'),
    }, ['kind']) },
  { name: 'mcp__phone__notify', description: '"Send the user a phone notification. HarmonyOS requires KH Go to be in the foreground for this execution; successful posting does not mean the user has seen it."',
    parameters: schema({ title: str('"Title"'), text: str('"Body"') }, ['title', 'text']) },
  { name: 'mcp__phone__clipboard', description: '"Read/write clipboard: set writes text; get:true reads (the system only allows foreground apps to read; if KH Go is not in the foreground it cannot read). HarmonyOS only supports set writing; get:true is explicitly not supported."',
    parameters: schema({ set: str('"Text to write"'), get: boolean('"Read clipboard"') }) },
  { name: 'mcp__phone__handoff', description: '"Hand the phone to the user to complete login, verification codes, payment, or steps you are unsure about; wait for the user to tap ’Continue’ or ’Stop’, up to 10 minutes. HarmonyOS does not return screenshots; Continue only proves this click, not that the third-party operation is complete."',
    parameters: schema({ reason: str('"What you need the user to do, in one sentence"') }, ['reason']) },
]);

export const phoneResultSchema = {
  type: 'object', additionalProperties: false,
  properties: {
    status: { type: 'string', enum: ['succeeded', 'failed', 'cancelled', 'timed_out', 'unknown'] },
    effect: { type: 'string', enum: ['none', 'opened_ui', 'notification_published', 'clipboard_written', 'reminder_scheduled'] },
    evidence: { type: 'string', enum: ['opened_ui', 'user_confirmed', 'unknown'] },
    dispatched: { type: 'boolean' }, code: { type: 'string' }, message: { type: 'string' },
  },
  required: ['status', 'effect', 'evidence', 'dispatched', 'code', 'message'],
};
