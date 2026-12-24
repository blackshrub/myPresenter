import { InstanceBase, InstanceStatus, type SomeCompanionConfigField } from '@companion-module/base';
import { Booth, type Status } from './booth.ts';
import { actions, feedbacks, presets, type Types, values, variables } from './definitions.ts';

const STATUS: Record<Status, [InstanceStatus, string?]> = {
  connecting: [InstanceStatus.Connecting],
  ok: [InstanceStatus.Ok],
  away: [InstanceStatus.Disconnected, 'No answer. Check the address, and “Allow local network” in myPresenter.'],
  token: [InstanceStatus.AuthenticationFailure, 'Wrong token. Copy it from Settings > More connections > Local API in myPresenter.'],
  old: [InstanceStatus.ConnectionFailure, 'This myPresenter is too old for the module. Update myPresenter.'],
};

export const UpgradeScripts = [];

export default class MyPresenter extends InstanceBase<Types> {
  #booth: Booth | undefined;
  #shown = '';
  #status: Status | undefined;

  async init(config: Types['config'], _first: boolean, secrets: Types['secrets']): Promise<void> {
    this.setVariableDefinitions(variables);
    this.setFeedbackDefinitions(feedbacks(() => this.#booth));
    this.#define();
    await this.configUpdated(config, secrets);
  }

  async configUpdated(config: Types['config'], secrets: Types['secrets']): Promise<void> {
    await this.destroy();
    if (!config.host) return this.updateStatus(InstanceStatus.BadConfig, 'Type the address of the myPresenter computer.');
    this.#booth = new Booth(config.host.trim(), Number(config.port) || 4710, secrets?.token?.trim() ?? '', {
      status: (status, detail) => {
        // It tries again every two seconds: "connecting" in between would only blink.
        if (status === 'connecting' && this.#status) return;
        this.#status = status;
        const [state, text] = STATUS[status];
        this.updateStatus(state, detail ?? text ?? null);
      },
      changed: () => this.#show(),
      presets: () => { this.#define(); this.checkAllFeedbacks(); },
      refused: (reason) => this.log('warn', `myPresenter refused the command: ${reason}`),
    });
    this.#show();
  }

  async destroy(): Promise<void> {
    this.#booth?.close();
    this.#booth = undefined;
    this.#status = undefined;
  }

  getConfigFields(): SomeCompanionConfigField[] {
    return [
      { type: 'static-text', id: 'help', width: 12, label: 'Before you connect',
        value: 'In myPresenter, open Settings > More connections > Local API. Enable “Allow local network” when Companion is on another computer.' },
      { type: 'textinput', id: 'host', width: 8, label: 'Address of the myPresenter computer', default: '127.0.0.1' },
      { type: 'number', id: 'port', width: 4, label: 'Port', default: 4710, min: 1, max: 65535 },
      { type: 'secret-text', id: 'token', width: 12, label: 'Token', description: 'Needed only when Companion is on another computer.' },
    ];
  }

  /** The names of the display presets are in the actions, the feedbacks and the ready buttons. */
  #define(): void {
    this.setActionDefinitions(actions(() => this.#booth));
    this.setFeedbackDefinitions(feedbacks(() => this.#booth));
    this.setPresetDefinitions(...presets(this.#booth, this.label));
  }

  /** Telemetry arrives many times a second: only a change goes to Companion. */
  #show(): void {
    const next = values(this.#booth), now = this.#booth?.now;
    const state = JSON.stringify([next, now?.standby, now?.stageTimer?.running, this.#booth?.ready]);
    if (state === this.#shown) return;
    this.#shown = state;
    this.setVariableValues(next);
    this.checkAllFeedbacks();
  }
}
