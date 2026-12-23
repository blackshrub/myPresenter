// Copied as it is from myPastoral, which has it from myGKBJ (FaithFlow mobile/sources/features/app-shell/otaStartup.ts): the owner's
// word was "samakan dengan mygkbj saja", and again "tiru mygkbj saja sudah perfect, jangan melenceng" after two
// additions of ours (a 6 s wait on the store's bundle, a minimum-bundle gate) held every cold start for seconds.
// Change it there first, then copy it here.

import type { UpdateCheckResult, UpdateFetchResult, UseUpdatesReturnType } from "expo-updates";
import type { AppStateStatus } from "react-native";

export const OTA_CHECK_TIMEOUT_MS = 2_000;
export const OTA_MIN_VISIBLE_MS = 3_000;
export const OTA_CONTINUE_AFTER_MS = 8_000;
export const OTA_DOWNLOAD_TIMEOUT_MS = 30_000;
export const OTA_RECHECK_INTERVAL_MS = 15 * 60_000;
export const OTA_RESUME_CHECK_INTERVAL_MS = 60_000;
export const OTA_OPERATION_TIMEOUT_MS = 60_000;
export const OTA_APPLY_TIMEOUT_MS = 10_000;

export interface OtaStartupState {
  phase: "checking" | "downloading" | "applying" | "idle";
  canContinue: boolean;
  updateReady?: boolean;
}

interface OtaStartupPorts {
  enabled: boolean;
  appState: AppStateStatus | null;
  onChange: (state: OtaStartupState) => void;
  check: () => Promise<UpdateCheckResult>;
  fetch: () => Promise<UpdateFetchResult>;
  reload: (canReload: () => boolean) => Promise<boolean>;
  onError: (error: unknown) => void;
  canAutoApply?: () => boolean;
  canApplyNow?: () => boolean;
}

/** Applies only behind startup, a genuine resume boundary, or an explicit action. */
export function createOtaStartup(ports: OtaStartupPorts) {
  let state: OtaStartupState = { phase: "idle", canContinue: false };
  let snapshot: UseUpdatesReturnType;
  let appState = ports.appState;
  let disposed = false;
  let gateOpen = false;
  let gateKind: "startup" | "resume" | "manual" = "startup";
  let gateRevision = 0;
  let backgrounded = false;
  let noticeDismissed = false;
  let applying = false;
  let busy = false;
  let staged = false;
  let observedNativeWork = false;
  let fetchAttempted = false;
  let lastCheckAt = 0;
  let operationRevision = 0;
  let operationStartedAt = 0;
  let updateShownAt: number | undefined;
  let checkTimer: ReturnType<typeof setTimeout> | undefined;
  let continueTimer: ReturnType<typeof setTimeout> | undefined;
  let downloadTimer: ReturnType<typeof setTimeout> | undefined;
  let applyTimer: ReturnType<typeof setTimeout> | undefined;
  let applyTimeout: ReturnType<typeof setTimeout> | undefined;
  let operationTimer: ReturnType<typeof setTimeout> | undefined;

  function publish(next: OtaStartupState) {
    const value = { ...next, updateReady: staged && !noticeDismissed };
    if (
      disposed ||
      (state.phase === value.phase &&
        state.canContinue === value.canContinue &&
        state.updateReady === value.updateReady)
    )
      return;
    state = value;
    ports.onChange(value);
  }

  function clearTimers() {
    clearTimeout(checkTimer);
    clearTimeout(continueTimer);
    clearTimeout(downloadTimer);
    clearTimeout(applyTimer);
    clearTimeout(applyTimeout);
  }

  function continueToApp() {
    gateOpen = false;
    gateRevision += 1;
    applying = false;
    updateShownAt = undefined;
    clearTimers();
    publish({ phase: "idle", canContinue: false });
  }

  function failed(error: unknown) {
    if (disposed) return;
    ports.onError(error);
    continueToApp();
  }

  function expireOperation() {
    if (!busy || Date.now() - operationStartedAt < OTA_OPERATION_TIMEOUT_MS) return;
    operationRevision += 1;
    busy = false;
    clearTimeout(operationTimer);
    failed(new Error("OTA operation timed out"));
  }

  function beginOperation() {
    busy = true;
    operationStartedAt = Date.now();
    const revision = ++operationRevision;
    operationTimer = setTimeout(expireOperation, OTA_OPERATION_TIMEOUT_MS);
    return revision;
  }

  function operationCurrent(revision: number) {
    return !disposed && revision === operationRevision;
  }

  function finishOperation(revision: number) {
    if (revision !== operationRevision) return;
    busy = false;
    clearTimeout(operationTimer);
  }

  function gateAllowed() {
    if (gateKind === "startup") return true;
    return (gateKind === "manual" ? ports.canApplyNow?.() : ports.canAutoApply?.()) ?? true;
  }

  function showDownload() {
    if (!gateOpen || applying || state.phase === "downloading") return;
    if (!gateAllowed()) {
      continueToApp();
      return;
    }
    clearTimeout(checkTimer);
    updateShownAt ??= performance.now();
    publish({ phase: "downloading", canContinue: false });
    continueTimer = setTimeout(() => {
      if (gateOpen && !applying) publish({ phase: "downloading", canContinue: true });
    }, OTA_CONTINUE_AFTER_MS);
    downloadTimer = setTimeout(continueToApp, OTA_DOWNLOAD_TIMEOUT_MS);
  }

  function applyReadyUpdate() {
    staged = true;
    operationRevision += 1;
    busy = false;
    clearTimeout(operationTimer);
    if (!gateOpen || disposed || applying || appState !== "active" || snapshot.isRestarting) {
      if (!applying) publish({ phase: "idle", canContinue: false });
      return;
    }
    if (!gateAllowed()) {
      continueToApp();
      return;
    }
    applying = true;
    clearTimers();
    updateShownAt ??= performance.now();
    publish({ phase: "applying", canContinue: false });
    const revision = gateRevision;
    const canReload = () =>
      !disposed && gateOpen && revision === gateRevision && appState === "active" && gateAllowed();
    applyTimeout = setTimeout(() => {
      if (revision === gateRevision) failed(new Error("OTA application timed out"));
    }, OTA_APPLY_TIMEOUT_MS);
    const remaining = Math.max(0, OTA_MIN_VISIBLE_MS - (performance.now() - updateShownAt));
    const reload = () => {
      if (!canReload()) {
        if (revision === gateRevision && !disposed) continueToApp();
        return;
      }
      // The adapter checks this again after painting/capturing the reload screen.
      ports
        .reload(canReload)
        .then((reloaded) => {
          if (reloaded === false && revision === gateRevision && !disposed) continueToApp();
        })
        .catch((error) => {
          if (revision === gateRevision && !disposed) failed(error);
        });
    };
    // Count download time, but never the initial check or a second JS startup.
    if (remaining > 0) applyTimer = setTimeout(reload, remaining);
    else reload();
  }

  async function download() {
    if (busy || staged || disposed || fetchAttempted) return;
    const revision = beginOperation();
    fetchAttempted = true;
    showDownload();
    try {
      const result = await ports.fetch();
      if (!operationCurrent(revision)) return;
      if (result.isNew || result.isRollBackToEmbedded) applyReadyUpdate();
      else if (!applying) continueToApp();
    } catch (error) {
      if (operationCurrent(revision)) failed(error);
    } finally {
      finishOperation(revision);
    }
  }

  async function check() {
    if (busy || staged || disposed || !ports.enabled) return;
    const revision = beginOperation();
    observedNativeWork = true;
    lastCheckAt = Date.now();
    fetchAttempted = false;
    try {
      const result = await ports.check();
      if (!operationCurrent(revision)) return;
      finishOperation(revision);
      if (result.isAvailable || result.isRollBackToEmbedded) await download();
      else if (!applying) continueToApp();
    } catch (error) {
      if (operationCurrent(revision)) failed(error);
    } finally {
      finishOperation(revision);
    }
  }

  function observe(next: UseUpdatesReturnType) {
    snapshot = next;
    if (disposed || !ports.enabled) return;
    const downloaded = next.downloadedUpdate;
    const alreadyRunning =
      downloaded &&
      typeof downloaded.updateId === "string" &&
      downloaded.updateId === next.currentlyRunning.updateId;
    if (next.isUpdatePending && !alreadyRunning) {
      applyReadyUpdate();
      return;
    }
    if (next.checkError || next.downloadError) {
      if (!busy && !next.isChecking && !next.isDownloading) {
        continueToApp();
        return;
      }
    }
    if (next.isDownloading || next.isUpdateAvailable) showDownload();
    if (next.isStartupProcedureRunning || next.isChecking || next.isDownloading) {
      observedNativeWork = true;
      return;
    }
    if (busy || applying || staged) return;
    if (next.isUpdateAvailable) {
      // Native ON_LOAD owns its download. Only fetch ourselves after it is idle.
      download().catch(failed);
    } else if (observedNativeWork || next.lastCheckForUpdateTimeSinceRestart || alreadyRunning) {
      continueToApp();
    } else {
      check().catch(failed);
    }
  }

  function canCheck(interval: number) {
    expireOperation();
    return (
      !disposed &&
      ports.enabled &&
      appState === "active" &&
      !busy &&
      !staged &&
      !snapshot.isStartupProcedureRunning &&
      !snapshot.isChecking &&
      !snapshot.isDownloading &&
      !snapshot.isRestarting &&
      Date.now() - lastCheckAt >= interval
    );
  }

  function resume() {
    noticeDismissed = false;
    if (!ports.enabled || disposed || snapshot.isRestarting) return;
    expireOperation();
    gateKind = "resume";
    gateRevision += 1;
    gateOpen = ports.canAutoApply?.() ?? true;
    updateShownAt = undefined;
    if (staged) {
      applyReadyUpdate();
      return;
    }
    if (gateOpen) checkTimer = setTimeout(continueToApp, OTA_CHECK_TIMEOUT_MS);
    if (canCheck(OTA_RESUME_CHECK_INTERVAL_MS)) check().catch(failed);
  }

  return {
    start(initial: UseUpdatesReturnType) {
      snapshot = initial;
      lastCheckAt = Date.now();
      gateOpen = ports.enabled && initial.restartCount === 0;
      publish({ phase: gateOpen ? "checking" : "idle", canContinue: false });
      if (gateOpen) checkTimer = setTimeout(continueToApp, OTA_CHECK_TIMEOUT_MS);
      observe(initial);
    },
    observe,
    continueToApp() {
      if (!applying) continueToApp();
    },
    onAppState(next: AppStateStatus) {
      if (disposed) return;
      const previous = appState;
      appState = next;
      if (next !== "active") {
        if (next === "background") backgrounded = true;
        continueToApp();
      } else if (previous !== "active" && backgrounded) {
        backgrounded = false;
        resume();
      }
    },
    checkInBackground() {
      if (canCheck(OTA_RECHECK_INTERVAL_MS)) check().catch(failed);
    },
    applyUpdate() {
      if (
        disposed ||
        !ports.enabled ||
        !staged ||
        applying ||
        appState !== "active" ||
        !(ports.canApplyNow?.() ?? true)
      )
        return;
      clearTimers();
      gateKind = "manual";
      gateRevision += 1;
      gateOpen = true;
      updateShownAt = undefined;
      noticeDismissed = false;
      applyReadyUpdate();
    },
    deferUpdate() {
      if (applying || disposed) return;
      noticeDismissed = true;
      continueToApp();
    },
    dispose() {
      disposed = true;
      gateOpen = false;
      clearTimers();
      clearTimeout(operationTimer);
    },
  };
}
