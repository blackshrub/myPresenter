// The connection to the local API of myPresenter: JSON text frames over one WebSocket.
// api/proto/mypresenter/api/v1/api.proto describes every message.
import { createHash } from 'node:crypto';

/** The parts of the telemetry that buttons use. The API leaves out a field that is empty, false or zero. */
export type Telemetry = {
  presentationId?: string;
  slide?: number;
  slides?: number;
  look?: string;
  lookPicked?: boolean;
  rundown?: string;
  stageMessage?: string;
  standby?: boolean;
  backgroundHidden?: boolean;
  stageTimer?: { remaining?: number; running?: boolean; runId?: string };
  cuePreview?: { presentationId?: string; slide?: number };
};
type Named = { id: string; name?: string };
type Changes = {
  presentationChanged?: { summary?: Named };
  presentationRemoved?: { id?: string };
  rundownChanged?: { id?: string; rundown?: Named };
  lookRenamed?: object;
  displayConfigurationChanged?: object;
};
type Message = {
  authChallenge?: { salt: string; challenge: string };
  welcome?: { protocolMinor?: number; readOnly?: boolean };
  snapshot?: { presentations?: Named[]; rundowns?: Named[]; looks?: string[] };
  telemetry?: Telemetry;
  response?: { id?: string; error?: { code?: string; message?: string }; displayPresets?: { presets?: { name?: string }[] } };
  event?: Changes;
};

export type Status = 'connecting' | 'ok' | 'away' | 'token' | 'old';
export type Listener = { status(status: Status, detail?: string): void; changed(): void; presets(): void; refused(reason: string): void };

/** The protocol that has every command of this module. */
const MINOR = 89;
const RETRY = 2000;
/** Telemetry arrives many times a second. Silence for this long means that the computer or the cable is gone. */
const SILENCE = 6000;

const digest = (text: string) => createHash('sha256').update(text).digest('base64');

export class Booth {
  now: Telemetry = {};
  presets: string[] = [];
  readonly titles = new Map<string, string>();
  readonly rundowns = new Map<string, string>();
  #socket: WebSocket | undefined;
  #timer: NodeJS.Timeout | undefined;
  #ready = false;
  #closed = false;
  #lastId = 0;
  readonly #url: string;
  readonly #token: string;
  readonly #on: Listener;

  constructor(host: string, port: number, token: string, on: Listener) {
    this.#url = `ws://${host.includes(':') ? `[${host}]` : host}:${port}/api`;
    this.#token = token;
    this.#on = on;
    this.#open();
  }

  get ready(): boolean { return this.#ready; }

  /** Sends one live command now. A command for a booth that is away is refused, never kept for later. */
  live(command: Record<string, unknown>): void {
    if (!this.#ready) throw new Error('myPresenter is not connected. The screens did not change.');
    this.#request({ live: command });
  }

  close(): void {
    this.#closed = true;
    clearTimeout(this.#timer);
    this.#drop();
  }

  #request(body: Record<string, unknown>): void {
    this.#send({ request: { id: String(++this.#lastId), ...body } });
  }

  #send(message: object): void { this.#socket?.send(JSON.stringify(message)); }

  #open(): void {
    this.#on.status('connecting');
    const socket = new WebSocket(this.#url);
    this.#socket = socket;
    const mine = (then: () => void) => () => { if (this.#socket === socket) then(); };
    socket.onopen = mine(() => this.#send({ hello: { protocolMajor: 1, protocolMinor: MINOR, client: 'companion', telemetry: true } }));
    socket.onmessage = (event) => {
      if (this.#socket !== socket) return;
      this.#wait(SILENCE);
      this.#receive(JSON.parse(String(event.data)) as Message);
    };
    socket.onerror = socket.onclose = mine(() => this.#away('away'));
    this.#wait(SILENCE);
  }

  #wait(time: number): void {
    clearTimeout(this.#timer);
    this.#timer = setTimeout(() => (this.#socket ? this.#away('away') : this.#open()), time);
  }

  #drop(): void {
    const socket = this.#socket;
    this.#socket = undefined;
    this.#ready = false;
    this.now = {};
    socket?.close();
  }

  /** Forgets what the screens showed: a button must not show an old slide. */
  #away(status: Status, detail?: string): void {
    this.#drop();
    if (this.#closed) return;
    this.#on.status(status, detail);
    this.#on.changed();
    this.#wait(status === 'away' ? RETRY : 5 * RETRY);
  }

  #receive(message: Message): void {
    const { authChallenge: ask, welcome, snapshot, telemetry, response, event } = message;
    if (ask) this.#send({ authenticate: { response: digest(digest(this.#token + ask.salt) + ask.challenge) } });
    if (welcome) {
      if ((welcome.protocolMinor ?? 0) < MINOR) return this.#away('old');
      this.#ready = true;
      this.#on.status('ok');
      this.#request({ getDisplayPresets: {} });
    }
    if (snapshot) {
      this.titles.clear();
      this.rundowns.clear();
      for (const one of snapshot.presentations ?? []) this.titles.set(one.id, one.name ?? '');
      for (const one of snapshot.rundowns ?? []) this.rundowns.set(one.id, one.name ?? '');
      this.#on.changed();
    }
    if (telemetry && this.#ready) {
      this.now = telemetry;
      this.#on.changed();
    }
    if (response?.displayPresets) {
      this.presets = (response.displayPresets.presets ?? []).flatMap((preset) => preset.name ?? []);
      this.#on.presets();
    }
    if (response?.error) {
      if (response.error.code === 'ERROR_CODE_UNAUTHORIZED') return this.#away('token');
      this.#on.refused(response.error.message ?? '');
    }
    if (event) this.#change(event);
  }

  #change({ presentationChanged, presentationRemoved, rundownChanged, lookRenamed, displayConfigurationChanged }: Changes): void {
    const song = presentationChanged?.summary, rundown = rundownChanged?.rundown;
    if (song) this.titles.set(song.id, song.name ?? '');
    if (presentationRemoved?.id) this.titles.delete(presentationRemoved.id);
    if (rundown) this.rundowns.set(rundown.id, rundown.name ?? '');
    else if (rundownChanged?.id) this.rundowns.delete(rundownChanged.id);
    if (song || rundown) this.#on.changed();
    if (lookRenamed || displayConfigurationChanged) this.#request({ getDisplayPresets: {} });
  }
}
