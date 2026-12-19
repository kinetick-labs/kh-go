// dsh/voice uses existing Dart / Android error numbers and does not pass off HMS error codes as Android ERROR_*.
export class VoiceFailure extends Error {
  code: string;
  voiceCode: number;
  constructor(code: string, message: string, voiceCode: number) {
    super(message); this.code = code; this.voiceCode = voiceCode;
  }
}

export interface VoiceNotice {
  type: string;
  text?: string;
  value?: number;
  code?: number;
}

export interface VoiceResource {
  start(): Promise<void>;
  finish(): Promise<Uint8Array | null>;
  cancel(): Promise<void>;
}

export function retiredVoice(): VoiceFailure {
  return new VoiceFailure('cancelled', 'Voice session canceled.', 5);
}
