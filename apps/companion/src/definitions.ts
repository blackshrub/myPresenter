// What a button can do and show. The words are those of the app.
import type {
  CompanionActionDefinitions, CompanionFeedbackDefinitions, CompanionPresetDefinitions, CompanionPresetSection, CompanionVariableDefinitions,
} from '@companion-module/base';
import type { Booth, Telemetry } from './booth.ts';

type None = Record<string, never>;
export type Types = {
  config: { host: string; port: number };
  secrets: { token?: string } | undefined;
  actions: {
    next: { options: None };
    previous: { options: None };
    next_card: { options: None };
    previous_card: { options: None };
    slide: { options: { number: number } };
    section: { options: { section: string } };
    clear: { options: { layer: string } };
    show_background: { options: None };
    undo: { options: None };
    standby: { options: { mode: string } };
    display_preset: { options: { preset: string } };
    display_preset_card: { options: None };
    stage_message: { options: { text: string } };
    timer_start: { options: { minutes: number } };
    timer_pause: { options: None };
    timer_end: { options: None };
  };
  feedbacks: {
    slide: { type: 'boolean'; options: { number: number } };
    clear: { type: 'boolean'; options: None };
    standby: { type: 'boolean'; options: None };
    display_preset: { type: 'boolean'; options: { preset: string } };
    stage_message: { type: 'boolean'; options: None };
    timer: { type: 'boolean'; options: { state: string } };
  };
  variables: Record<'title' | 'slide' | 'slides' | 'next_title' | 'next_slide' | 'rundown' | 'display_preset' | 'stage_message' | 'stage_timer', string>;
};

const RED = 0xb4232a, GREEN = 0x1d7a4f, AMBER = 0xb36b00, WHITE = 0xffffff, BLACK = 0x000000;

// The letters that the app also uses to jump to a part of a song.
const SECTIONS = ['Verse', 'PreChorus', 'Chorus', 'Bridge', 'Refrain', 'Tag', 'Ending', 'Outro'];
const LAYERS = [
  { id: 'LAYER_SLIDE', label: 'Clear slide' },
  { id: 'LAYER_BACKGROUND', label: 'Clear background' },
  { id: 'LAYER_PROPS', label: 'Clear graphics' },
  { id: 'LAYER_AUDIO', label: 'Clear audio' },
  { id: 'LAYER_MESSAGES', label: 'Clear Stage message' },
  { id: 'LAYER_ALL', label: 'Clear all' },
];

const timerState = (now: Telemetry): string => {
  const timer = now.stageTimer;
  return !timer ? 'none' : (timer.remaining ?? 0) < 0 ? 'over' : timer.running ? 'running' : 'paused';
};

/** 312.4 seconds: "5:13", and "-0:05" when the time is over, as the Stage screen counts. */
export function clock(seconds: number): string {
  const all = Math.ceil(seconds), left = Math.abs(all);
  const [h, m, s] = [Math.trunc(left / 3600), Math.trunc(left / 60) % 60, String(left % 60).padStart(2, '0')];
  return `${all < 0 ? '-' : ''}${h ? `${h}:${String(m).padStart(2, '0')}` : m}:${s}`;
}

export function values(booth: Booth | undefined): Types['variables'] {
  const now = booth?.now ?? {}, next = now.cuePreview;
  const title = (id?: string) => (id && booth?.titles.get(id)) || '';
  const on = now.slide !== undefined;
  return {
    title: on ? title(now.presentationId) : '',
    slide: on ? String(now.slide! + 1) : '',
    slides: on ? String(now.slides ?? 0) : '',
    next_title: next?.slide === undefined ? '' : title(next.presentationId),
    next_slide: next?.slide === undefined ? '' : String(next.slide + 1),
    rundown: (now.rundown && booth?.rundowns.get(now.rundown)) || '',
    display_preset: now.look ?? '',
    stage_message: now.stageMessage ?? '',
    stage_timer: now.stageTimer ? clock(now.stageTimer.remaining ?? 0) : '',
  };
}

export const variables: CompanionVariableDefinitions<Types['variables']> = {
  title: { name: 'Title on the screens' },
  slide: { name: 'Number of the slide on the screens' },
  slides: { name: 'Number of slides in this title' },
  next_title: { name: 'Title of the next slide' },
  next_slide: { name: 'Number of the next slide' },
  rundown: { name: 'Rundown' },
  display_preset: { name: 'Display preset on the screens' },
  stage_message: { name: 'Stage message' },
  stage_timer: { name: 'Time left on the Stage timer' },
};

const choices = (booth: Booth | undefined) => (booth?.presets ?? []).map((name) => ({ id: name, label: name }));

export function actions(booth: () => Booth | undefined): CompanionActionDefinitions<Types['actions']> {
  const live = (command: Record<string, unknown>) => {
    const now = booth();
    if (!now) throw new Error('myPresenter is not connected. The screens did not change.');
    now.live(command);
  };
  const plain = (name: string, command: Record<string, unknown>, description?: string) =>
    ({ name, description, options: [], callback: () => live(command) });
  const timer = (action: Record<string, unknown>) => {
    const runId = booth()?.now.stageTimer?.runId;
    if (runId) live({ stageTimer: { ...action, runId } });
  };
  return {
    next: plain('Next slide', { next: {} }, 'Follows the rundown, also to the next card.'),
    previous: plain('Previous slide', { previous: {} }),
    next_card: plain('Next card', { nextItem: {} }, 'Shows the next card in the rundown.'),
    previous_card: plain('Previous card', { previousItem: {} }),
    slide: {
      name: 'Slide by number', description: 'Shows one slide of the title that is on the screens.',
      options: [{ type: 'number', id: 'number', label: 'Slide', default: 1, min: 1, max: 999 }],
      callback: ({ options }) => live({ goNumber: Number(options.number) }),
    },
    section: {
      name: 'Next part of the song', description: 'Shows the next Verse, Chorus or other part. After the last one it starts again from the first.',
      options: [{ type: 'dropdown', id: 'section', label: 'Part', default: 'Chorus', allowCustom: true, choices: SECTIONS.map((name) => ({ id: name, label: name })) }],
      callback: ({ options }) => live({ goSection: String(options.section) }),
    },
    clear: {
      name: 'Clear', description: '“Clear all” also stops the music and the Stage timer.',
      options: [{ type: 'dropdown', id: 'layer', label: 'What to clear', default: 'LAYER_SLIDE', choices: LAYERS }],
      callback: ({ options }) => live({ clear: String(options.layer) }),
    },
    show_background: plain('Show the background again', { showBackground: {} }),
    undo: plain('Undo', { undo: {} }, 'Brings back what the last clear or display change took away.'),
    standby: {
      name: 'Logo or black screen', description: 'Hides the slide on every screen except Stage.',
      options: [{ type: 'dropdown', id: 'mode', label: 'Do this', default: 'toggle', choices: [
        { id: 'toggle', label: 'Show or hide' }, { id: 'on', label: 'Show' }, { id: 'off', label: 'Hide' }] }],
      callback: ({ options }) => live({ standby: options.mode === 'toggle' ? !booth()?.now.standby : options.mode === 'on' }),
    },
    display_preset: {
      name: 'Display preset', description: 'Uses this preset until the next card.',
      options: [{ type: 'dropdown', id: 'preset', label: 'Preset', default: choices(booth())[0]?.id ?? '', allowCustom: true, choices: choices(booth()) }],
      callback: ({ options }) => live({ setDisplayPreset: String(options.preset) }),
    },
    display_preset_card: plain('Display preset from the card', { autoDisplayPreset: {} }, 'Uses the preset of the card again.'),
    stage_message: {
      name: 'Stage message', description: 'Shows a message on the Stage screen only. An empty text removes it.',
      options: [{ type: 'textinput', id: 'text', label: 'Message', default: '', useVariables: true }],
      callback: ({ options }) => { const text = String(options.text).trim(); live({ stageMessage: text ? { text } : {} }); },
    },
    timer_start: {
      name: 'Start the Stage timer', description: 'Shows a countdown on the Stage screen. Does nothing while a Stage timer is on.',
      options: [{ type: 'number', id: 'minutes', label: 'Minutes', default: 5, min: 1, max: 1440 }],
      callback: ({ options }) => { if (!booth()?.now.stageTimer) live({ stageTimer: { startSeconds: Math.round(Number(options.minutes) * 60) } }); },
    },
    timer_pause: { name: 'Pause or continue the Stage timer', options: [], callback: () => timer(booth()?.now.stageTimer?.running ? { pause: {} } : { resume: {} }) },
    timer_end: { name: 'End the Stage timer', options: [], callback: () => timer({ end: {} }) },
  };
}

export function feedbacks(booth: () => Booth | undefined): CompanionFeedbackDefinitions<Types['feedbacks']> {
  const now = () => booth()?.now ?? {};
  const style = (bgcolor: number) => ({ bgcolor, color: WHITE });
  return {
    slide: {
      type: 'boolean', name: 'This slide is on the screens', defaultStyle: style(RED),
      options: [{ type: 'number', id: 'number', label: 'Slide', default: 1, min: 1, max: 999 }],
      callback: ({ options }) => now().slide === Number(options.number) - 1,
    },
    clear: {
      type: 'boolean', name: 'No slide is on the screens', defaultStyle: style(AMBER), options: [],
      callback: () => booth()?.ready === true && now().slide === undefined,
    },
    standby: { type: 'boolean', name: 'Logo or black screen is on', defaultStyle: style(AMBER), options: [], callback: () => now().standby === true },
    display_preset: {
      type: 'boolean', name: 'This display preset is on the screens', defaultStyle: style(GREEN),
      options: [{ type: 'dropdown', id: 'preset', label: 'Preset', default: choices(booth())[0]?.id ?? '', allowCustom: true, choices: choices(booth()) }],
      callback: ({ options }) => now().look !== undefined && now().look === options.preset,
    },
    stage_message: { type: 'boolean', name: 'A Stage message is on', defaultStyle: style(GREEN), options: [], callback: () => !!now().stageMessage },
    timer: {
      type: 'boolean', name: 'Stage timer', defaultStyle: style(GREEN),
      options: [{ type: 'dropdown', id: 'state', label: 'State', default: 'running', choices: [
        { id: 'running', label: 'Runs' }, { id: 'paused', label: 'Is paused' }, { id: 'over', label: 'Time is over' }] }],
      callback: ({ options }) => timerState(now()) === options.state,
    },
  };
}

type Presets = CompanionPresetDefinitions<Types>;
type Preset = NonNullable<Presets[string]>;
type Down = Extract<Preset, { type: 'simple' }>['steps'][number]['down'];
type Lights = Extract<Preset, { type: 'simple' }>['feedbacks'];

/** One size for nearly all words, so a row of buttons looks even. Only a text that does not fit gets a smaller one. */
function textSize(text: string): 'auto' | number {
  const longest = Math.max(...text.split(/\s/).map((word) => word.length));
  if (longest <= 8 && text.length <= 24) return 14;
  return longest <= 10 && text.length <= 30 ? 12 : 'auto';
}

/** Buttons that are ready to use. `label` is the connection's name in Companion, for its variables. */
export function presets(booth: Booth | undefined, label: string): [CompanionPresetSection<Types>[], Presets] {
  const all: Presets = {};
  const button = (id: string, name: string, text: string, down: Down, feedbacks: Lights = [], bgcolor = BLACK, size: 'auto' | number = textSize(text)) => {
    all[id] = { type: 'simple', name, style: { text, size, color: WHITE, bgcolor, show_topbar: false }, steps: [{ down, up: [] }], feedbacks };
    return id;
  };
  const group = (id: string, name: string, presets: string[]) => ({ id, name, type: 'simple' as const, presets });
  const slides = [
    button('previous', 'Previous slide', 'Previous', [{ actionId: 'previous', options: {} }]),
    button('next', 'Next slide', 'Next', [{ actionId: 'next', options: {} }], [], GREEN),
    button('previous_card', 'Previous card', 'Previous\ncard', [{ actionId: 'previous_card', options: {} }]),
    button('next_card', 'Next card', 'Next\ncard', [{ actionId: 'next_card', options: {} }]),
    button('on_screens', 'What is on the screens', `$(${label}:title)\n$(${label}:slide)/$(${label}:slides)`, [], [], BLACK, 'auto'),
    button('up_next', 'The next slide', `$(${label}:next_title)\n$(${label}:next_slide)`, [], [], BLACK, 'auto'),
  ];
  const parts = SECTIONS.map((name) => button(`section_${name.toLowerCase()}`, `Next ${name}`, name, [{ actionId: 'section', options: { section: name } }]));
  const numbers = Array.from({ length: 16 }, (_, i) => i + 1).map((number) => button(`slide_${number}`, `Slide ${number}`, String(number),
    [{ actionId: 'slide', options: { number } }], [{ feedbackId: 'slide', options: { number }, style: { bgcolor: RED, color: WHITE } }], BLACK, 44));
  const amber = { bgcolor: AMBER, color: WHITE };
  const clear = [
    button('standby', 'Logo or black screen', 'Logo or\nblack', [{ actionId: 'standby', options: { mode: 'toggle' } }], [{ feedbackId: 'standby', options: {}, style: amber }]),
    ...LAYERS.map(({ id, label: name }) => button(`clear_${id.slice(6).toLowerCase()}`, name, name.replace(' ', '\n'), [{ actionId: 'clear', options: { layer: id } }],
      id === 'LAYER_SLIDE' ? [{ feedbackId: 'clear', options: {}, style: amber }] : [])),
    button('undo', 'Undo', 'Undo', [{ actionId: 'undo', options: {} }]),
  ];
  const displays = [
    ...(booth?.presets ?? []).map((preset, i) => button(`display_${i}`, `Display preset: ${preset}`, preset, [{ actionId: 'display_preset', options: { preset } }],
      [{ feedbackId: 'display_preset', options: { preset }, style: { bgcolor: GREEN, color: WHITE } }])),
    button('display_card', 'Display preset from the card', 'From\ncard', [{ actionId: 'display_preset_card', options: {} }]),
  ];
  const lights: Lights = [
    { feedbackId: 'timer', options: { state: 'running' }, style: { bgcolor: GREEN, color: WHITE } },
    { feedbackId: 'timer', options: { state: 'paused' }, style: amber },
    { feedbackId: 'timer', options: { state: 'over' }, style: { bgcolor: RED, color: WHITE } },
  ];
  const stage = [
    ...[5, 10, 20, 30].map((minutes) => button(`timer_${minutes}`, `Start a Stage timer of ${minutes} minutes`, `Timer\n${minutes} min`, [{ actionId: 'timer_start', options: { minutes } }])),
    button('timer_left', 'Time left on the Stage timer. Press to pause or continue', `Time left\n$(${label}:stage_timer)`, [{ actionId: 'timer_pause', options: {} }], lights, BLACK, 14),
    button('timer_end', 'End the Stage timer', 'End\ntimer', [{ actionId: 'timer_end', options: {} }]),
    button('message', 'Show a Stage message', '5 minutes\nleft', [{ actionId: 'stage_message', options: { text: '5 minutes left' } }],
      [{ feedbackId: 'stage_message', options: {}, style: { bgcolor: GREEN, color: WHITE } }]),
    button('message_clear', 'Clear the Stage message', 'Clear\nmessage', [{ actionId: 'stage_message', options: { text: '' } }]),
  ];
  return [[
    { id: 'slides', name: 'Slides', definitions: [group('move', 'Move', slides), group('parts', 'Parts of the song', parts), group('numbers', 'Slides by number', numbers)] },
    { id: 'screens', name: 'Screens', definitions: [group('clear', 'Clear', clear), group('displays', 'Display presets', displays)] },
    { id: 'stage', name: 'Stage', definitions: [group('timer', 'Timer and message', stage)] },
  ], all];
}
