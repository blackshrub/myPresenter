import { useEffectEvent, useLayoutEffect, useRef, useState } from "react";
import { View } from "react-native";
import { Button, Notice, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { FormatMark, fileFormat } from "@/components/format-mark";
import {
  ArrowCounterClockwise,
  ArrowRight,
  Books,
  CheckCircle,
  Clock,
  CloudArrowUp,
  DotsThree,
  DownloadSimple,
  File,
  FileVideo,
  Pause,
  Image as Picture,
  Play,
  Rows,
  Trash,
  UploadSimple,
  X,
} from "@/components/icons";
import { StatusMark } from "@/components/motion";
import { Progress } from "@/components/progress";
import { Confirm, Sheet, useSheetExit } from "@/components/sheet";
import { boothName, useBooth } from "@/features/booths/workspace";
import { assign, usePlan } from "@/features/rundowns/edit";
import { attachmentsFor, canChangeLink, categoryOf, locked, withItem } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem, retryNotice } from "@/i18n/problem";
import { download, pick, type Source } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import { feedback } from "@/platform/haptics";
import { call, endpoint, retryDeadline } from "@/services/api/client";
import type { Attachment, Item } from "@/services/api/routes";
import { color, radius } from "@/theme/tokens";
import { activityLabel, useBoothDownload } from "./activity";
import { ImportLink, LinkButton } from "./import-link";
import { useTransfers } from "./provider";
import { receiptLabel, receiptTime, transferLabel } from "./receipt";
import { checkFormat, pickFiles, size, type UploadJob, validFile } from "./transfers";

function FileName({ name }: { name: string }) {
  // Keep the extension with the end of a long name without adding characters.
  const tail = /[\p{L}\p{N}]{1,4}\.[a-z0-9]{2,4}$/iu.exec(name);
  if (!tail) return <Text variant="label">{name}</Text>;
  return (
    <Text variant="label">
      {name.slice(0, tail.index)}
      <Text variant="label" numberOfLines={1}>
        {tail[0]}
      </Text>
    </Text>
  );
}

export function TransferProgress({ job }: { job: UploadJob }) {
  const uploads = useTransfers();
  const { reachable } = usePlan();
  const t = useT();
  const [error, report] = useState("");
  const stage = job.step;
  const until = reachable && (stage === "ready" || stage === "cancel") && retryDeadline(job.retryAt);
  const checking = stage === "checking";
  // Only acknowledged bytes advance the meter. The attachment receipt completes it.
  const percent = Math.min(99, Math.floor((100 * job.offset) / job.bytes));
  const label = transferLabel(stage);
  const restart = async () => {
    report("");
    try {
      if (stage === "missing") {
        const [file] = await pick(false);
        if (file) await uploads.resume(job, file);
      } else await uploads.resume(job);
    } catch (e) {
      report(problem(e));
    }
  };
  return (
    <View style={[styles.tight, { padding: 12, backgroundColor: color.panel, borderRadius: radius.field }]}>
      <FileName name={job.name} />
      <View style={styles.between}>
        <Text accessibilityLiveRegion="polite" variant="small" style={styles.fill}>
          {label}
        </Text>
        <Text variant="caption" style={{ flexShrink: 0, fontVariant: ["tabular-nums"] }}>
          {percent}%
        </Text>
      </View>
      <Progress label={t("Upload to myPlan · {{name}}", { name: job.name })} value={percent} />
      {checking && !!job.check?.total && (
        <Text variant="small" muted>
          {t("Pages checked · {{done}} of {{total}}", { done: job.check.done ?? 0, total: job.check.total })}
        </Text>
      )}
      {stage === "sending" && (
        <Text variant="small" muted>
          {t("Received {{sent}} of {{total}}", { sent: size(job.offset), total: size(job.bytes) })}
        </Text>
      )}
      {job.local === false && (
        <Notice tone="wait">{t("Keep this app open. You may need to select the file again.")}</Notice>
      )}
      {!!until && !job.error && (
        <Text variant="small" accessibilityLiveRegion="polite">
          {retryNotice(until)}
        </Text>
      )}
      {!!(job.error || error) && (
        <Text variant="small" tone={color.danger}>
          {error || job.error}
        </Text>
      )}
      {!checking && stage !== "cancel" && (
        <View style={styles.wrap}>
          {stage === "paused" || stage === "error" || stage === "missing" ? (
            <Button
              small
              icon={stage === "error" ? ArrowCounterClockwise : Play}
              label={t(stage === "error" ? "Try again" : stage === "missing" ? "Choose file" : "Resume")}
              onPress={() => void restart()}
            />
          ) : (
            <Button
              small
              icon={Pause}
              disabled={stage === "preparing" && job.local == null}
              label={t("Pause")}
              onPress={() => uploads.pause(job)}
            />
          )}
          <Button
            small
            tone="quiet"
            icon={X}
            label={t("Cancel upload")}
            onPress={() => void uploads.cancel(job)}
          />
        </View>
      )}
    </View>
  );
}

export function Receipt({ file }: { file: Attachment }) {
  const { booth } = useBooth();
  const Glyph = file.arrived ? CheckCircle : CloudArrowUp;
  const tone = file.arrived ? color.good : file.downloadFailed ? color.danger : color.wait;
  return (
    <View style={[styles.row, { alignItems: "flex-start" }]}>
      <View style={{ paddingTop: 3 }}>
        <StatusMark confirmed={!!file.arrived}>
          <Glyph size={15} color={tone} />
        </StatusMark>
      </View>
      <View style={[styles.fill, styles.wrap, { rowGap: 2 }]}>
        <Text
          testID={file.arrived ? `received-${file.id}` : undefined}
          variant="small"
          tone={tone}
          accessibilityLiveRegion="polite"
        >
          {receiptLabel(file)}
        </Text>
        {!!file.arrived && (
          <Text variant="caption" muted>
            {boothName(booth)} · {receiptTime(file.arrived)}
          </Text>
        )}
      </View>
    </View>
  );
}

export function CardFiles({ item }: { item: Item }) {
  const {
    data,
    doc,
    tab,
    booth,
    queue,
    job,
    flush,
    editable,
    reachable,
    pending,
    reload,
    arrange,
    fileChoice,
    chooseMaterial,
    cachedMedia,
    drop,
    edit,
    show,
  } = usePlan();
  const uploads = useTransfers();
  const attachments = attachmentsFor(data, doc, item);
  const downloading = useBoothDownload(booth.id, attachments);
  const jobs = uploads.jobs.filter((row) => row.doc === doc.id && row.item === item.id);
  const [exit, leave] = useSheetExit();
  const [action, select] = useState<Attachment>();
  const [link, openImport] = useState(false);
  const linkOrigin = useRef<React.ComponentRef<typeof View>>(null);
  const remote = [...uploads.imports].filter((row) => row.doc === doc.id && row.item === item.id);
  const [remove, ask] = useState(false);
  const [error, report] = useState("");
  const [busy, setBusy] = useState(false);
  const t = useT();
  const category = categoryOf(item, data.presentations);
  const allowed = editable && !locked(item);
  const deck = category?.id === "PPT";
  const files = deck
    ? [...attachments].sort((a, b) =>
        a.name.localeCompare(b.name, "en", { numeric: true, sensitivity: "base" }),
      )
    : attachments;
  const speaker = data.speakers.find((s) => s.document === doc.id && s.item === item.id);
  const guestImages = speaker?.files.flatMap((s) =>
    files.filter((f) => f.version === s.version && f.mime.startsWith("image/")),
  );
  const pictures = guestImages?.length ? guestImages : files.filter((f) => f.mime.startsWith("image/"));
  const materials = allowed && data.features.includes("planMaterials");
  const prepare = materials && item.placeholder !== undefined;
  const active = !prepare && files.find((file) => file.usedBy === item.id);
  const candidates = prepare
    ? files.filter((file) =>
        deck
          ? /\.(pdf|pptx)$/i.test(file.name)
          : category?.id === "Media" && (file.mime.startsWith("image/") || file.mime === "video/mp4"),
      )
    : [];
  const choices = candidates.length + Number(prepare && deck && !!pictures.length);
  const selecting = files.some((f) => uploads.selecting.has(f.version));
  const saving = selecting || busy || !!jobs.length || !!remote.length || !reachable;
  const waitForBooth = saving || !data.confirmed || !!pending;
  const canQueue = data.placements !== undefined;
  const selected = fileChoice && !fileChoice.issue;
  const isSelected = (file: Attachment) =>
    selected && fileChoice.files.some((ref) => ref.id === file.id && ref.version === file.version);
  // The gateway must own the exact selected versions. A completed transfer
  // alone does not mean the card can be delivered without this device.
  const queuedFiles = selected
    ? fileChoice.files.map((ref) => files.find((file) => file.id === ref.id && file.version === ref.version))
    : [];
  const safeToClose =
    !!queuedFiles.length &&
    queuedFiles.every((file) => file && !file.downloadFailed && !uploads.unselected.has(file.version)) &&
    queuedFiles.some((file) => !file?.arrived) &&
    !saving &&
    !error &&
    !queue.jobs.size &&
    !queue.storageError &&
    !uploads.jobs.length &&
    !uploads.imports.size &&
    !uploads.selecting.size &&
    !data.pending.some((p) => p.issue) &&
    !data.placements?.some((p) => p.issue);
  function placeFiles(list: Attachment[]) {
    feedback("select");
    for (const file of list) uploads.unselected.delete(file.version);
    if (canQueue && (fileChoice || !data.confirmed || pending || list.some((file) => !file.arrived))) {
      void run(async () => {
        await chooseMaterial(list);
        focusAction("cancel-selection");
      });
    } else arrange(list);
  }
  const hasContent = !!(files.length || jobs.length || remote.length);
  const preparing = !hasContent && busy && drop?.item === item.id;
  const deckLink =
    allowed &&
    deck &&
    // Also after the first file is in use. The presentation the PIC picks replaces it.
    canChangeLink(item) &&
    !item.sequenceId &&
    (materials || data.features.includes("serverCanva"));
  const path = (file: Attachment) => ({ id: booth.id, doc: file.document, item: file.item, asset: file.id });
  async function run(op: () => Promise<void>) {
    if (busy) return;
    setBusy(true);
    report("");
    try {
      await op();
      leave(() => {
        select(undefined);
        ask(false);
      });
    } catch (e) {
      report(problem(e));
    } finally {
      setBusy(false);
    }
  }
  async function add(file?: Attachment, dropped?: Source[], useFor?: NonNullable<typeof drop>["useFor"]) {
    const sources = dropped ?? (await pickFiles(category?.id, data.features, !file));
    if (!sources.length) return;
    if (dropped) for (const source of dropped) checkFormat(source.name, category?.id, data.features);
    if (!file && sources.length === 1 && files.length) {
      const [source] = sources;
      validFile(source);
      const name = source.name.normalize().toLowerCase();
      const matches = files.filter((f) => f.name.normalize().toLowerCase() === name);
      show({ item: item.id, source, replace: matches.length === 1 ? matches[0] : undefined });
      return;
    }
    if (job && reachable) await flush();
    await uploads.add({ tab, doc: doc.id, item: item.id, useFor }, sources, file);
  }
  const receive = useEffectEvent((sources: Source[]) => {
    if (allowed && sources.length) void run(() => add(undefined, sources, drop?.useFor));
  });
  useLayoutEffect(() => {
    if (drop?.item === item.id) receive(drop.take());
  }, [drop, item.id]);
  async function discard(file: Attachment) {
    await call("removeAttachment", { path: path(file), header: { "If-Match": `"${file.version}"` } });
    await reload();
  }
  const cancel = allowed && fileChoice && (
    <Button
      small
      tone="quiet"
      testID="cancel-selection"
      label={t(fileChoice.issue ? "Dismiss" : "Cancel selection")}
      disabled={saving}
      onPress={() =>
        void run(async () => {
          await chooseMaterial();
          focusAction(`select-${fileChoice.files[0]?.id}`);
        })
      }
    />
  );
  return (
    <>
      {fileChoice && (fileChoice.issue || !fileChoice.files.length) && (
        <Notice tone={fileChoice.issue ? "fault" : "info"} action={cancel}>
          {fileChoice.issue
            ? t(
                fileChoice.issue === "changed"
                  ? "The file or card changed. Review the selection."
                  : "The booth could not import this file. Check it and select it again.",
              )
            : t("{{name}} will be used when the booth is ready.", { name: fileChoice.name })}
        </Notice>
      )}
      {!fileChoice && !files.length && !jobs.length && !remote.length && (
        <Text variant="subheading" accessibilityLiveRegion="polite">
          {preparing ? transferLabel("preparing") : t("No files yet")}
        </Text>
      )}
      {remote.map((row) => (
        <Notice
          key={row.name}
          tone={row.error ? "fault" : "info"}
          action={
            <View style={styles.wrap}>
              {row.error && (
                <Button
                  small
                  label={t("Try again")}
                  disabled={!reachable || !allowed}
                  onPress={() => {
                    uploads.cancelImport(row);
                    void uploads.importFile(row, { name: row.name, source: row.source }, flush, row.replace);
                  }}
                />
              )}
              <Button
                small
                tone="quiet"
                label={t(row.error ? "Dismiss" : "Cancel")}
                onPress={() => uploads.cancelImport(row)}
              />
            </View>
          }
        >
          {[
            row.name,
            row.error ||
              t(
                "link" in row.source
                  ? "Downloading and checking the Drive file…"
                  : row.source.video
                    ? "Preparing and checking the MP4…"
                    : "Checking the poster…",
              ),
          ].join(" · ")}
        </Notice>
      ))}
      {jobs.map((j) => (
        <TransferProgress job={j} key={j.upload} />
      ))}
      {prepare && deck && !!files.length && !choices && !jobs.length && !remote.length && (
        <Text muted variant="small">
          {t("Add slides first. Then you can place videos between slides.")}
        </Text>
      )}
      {!fileChoice && !selecting && choices > 1 && (canQueue || files.some((file) => file.arrived)) && (
        <Text variant="label" tone={color.info} accessibilityLiveRegion="polite">
          {t("Select a file for this card")}
        </Text>
      )}
      {prepare && !selected && !selecting && files.some((f) => uploads.unselected.has(f.version)) && (
        <Notice tone="wait">{t("File saved. Select it below to use it on this card.")}</Notice>
      )}
      {safeToClose && (
        <View style={[styles.row, { alignItems: "flex-start", gap: 6 }]} testID="safe-to-close">
          <Clock size={17} color={color.info} />
          <Text variant="small" tone={color.info} accessibilityLiveRegion="polite" style={styles.fill}>
            {t(
              data.confirmed
                ? "Waiting for {{booth}} to receive the files. You can close myPlan."
                : "You can close myPlan. {{booth}} will download the files when it reconnects.",
              { booth: boothName(booth) },
            )}
          </Text>
        </View>
      )}
      {selected && fileChoice.files.length > 1 && cancel}
      {prepare && !selecting && deck && !!pictures.length && !pictures.every(isSelected) && (
        <View style={styles.tight}>
          <Button
            label={t(
              pictures.length === 1 ? "Create slide from image" : "Create slides from {{count}} images",
              { count: pictures.length },
            )}
            tone={choices > 1 ? "secondary" : "primary"}
            icon={Picture}
            testID={`select-${pictures[0].id}`}
            onPress={() => placeFiles(pictures)}
            disabled={saving || (!canQueue && (waitForBooth || pictures.some((p) => !p.arrived)))}
          />
          <Text muted variant="small">
            {t(
              !canQueue && pictures.some((p) => !p.arrived)
                ? "Waiting for the booth to receive all images."
                : guestImages?.length
                  ? "The slides follow the speaker’s order."
                  : "Images follow filename order. You can rearrange the slides.",
            )}
          </Text>
        </View>
      )}
      {files.map((file) => {
        const format = fileFormat(file.name);
        const download = downloading?.id === file.id ? downloading : undefined;
        const uploaded = uploads.lastUpload === file.version;
        // The upload receipt precedes the card assignment. Keep each phase
        // next to its file and wait for the gateway to confirm selection.
        const linking = prepare && !selected && uploads.selecting.has(file.version);
        const stored =
          (download ||
            !!pending ||
            linking ||
            isSelected(file) ||
            (canQueue && prepare && !data.confirmed)) &&
          !file.arrived &&
          !file.downloadFailed;
        const Glyph = file.mime.startsWith("image")
          ? Picture
          : file.mime.startsWith("video")
            ? FileVideo
            : File;
        return (
          <View
            style={[styles.tight, { borderBottomWidth: 1, borderColor: color.line, paddingBottom: 14 }]}
            key={file.id}
          >
            <View style={styles.row}>
              {format ? (
                <FormatMark kind={format} size={25} />
              ) : (
                <View>
                  <Glyph size={23} />
                </View>
              )}
              <View style={styles.fill}>
                {(linking || isSelected(file)) && (
                  <Text variant="caption" tone={color.info} accessibilityLiveRegion="polite">
                    {t(linking ? "Linking file to card…" : "Selected for this card")}
                  </Text>
                )}
                {file.usedBy && item.placeholder === undefined && (
                  <View style={[styles.row, { gap: 4 }]}>
                    <CheckCircle weight="fill" size={15} color={color.good} />
                    <Text variant="caption" tone={color.good} style={styles.shrink}>
                      {t(file.usedBy === item.id ? "In use on this card" : "In the playback order")}
                    </Text>
                  </View>
                )}
                <FileName name={file.name} />
                <Text
                  muted
                  variant="small"
                  accessibilityLiveRegion={stored || uploaded ? "polite" : undefined}
                >
                  {size(file.bytes)}
                  {uploaded && !linking ? ` · ${t("Upload 100%")}` : ""}
                  {stored || (uploaded && file.arrived) ? ` · ${t("Saved in myPlan")}` : ""}
                  {file.edited ? ` · ${t("Edited at booth")}` : ""}
                </Text>
              </View>
              <Button
                testID={file === active ? "assignment-return" : undefined}
                label={t("File actions for {{name}}", { name: file.name })}
                onlyIcon
                small
                tone="quiet"
                icon={DotsThree}
                onPress={() => {
                  report("");
                  select(file);
                }}
              />
            </View>
            {!stored && <Receipt file={file} />}
            {download && (
              <Text variant="small" tone={color.info}>
                {activityLabel(t, download.transferred, file.bytes)}
              </Text>
            )}
            {isSelected(file) && fileChoice?.files.length === 1 && cancel}
            {candidates.includes(file) && !selected && !selecting && (
              <Button
                disabled={saving || (!canQueue && (waitForBooth || !file.arrived))}
                tone={choices > 1 ? "quiet" : "primary"}
                end={choices > 1 ? ArrowRight : undefined}
                style={choices > 1 ? { alignSelf: "flex-start", paddingHorizontal: 4 } : undefined}
                testID={`select-${file.id}`}
                label={t("Use on this card")}
                accessibilityLabel={t("Use {{name}} on this card", { name: file.name })}
                onPress={() => placeFiles([file])}
              />
            )}
          </View>
        );
      })}
      {allowed && !preparing && (
        <View style={styles.tight}>
          <View
            style={hasContent ? [styles.wrap, { justifyContent: "space-between", gap: 4 }] : styles.tight}
          >
            <Button
              label={t("Upload files")}
              icon={UploadSimple}
              tone={hasContent ? "quiet" : "primary"}
              style={hasContent ? { paddingHorizontal: 8 } : undefined}
              testID="attach"
              nativeID={busy ? undefined : `drop-button-${item.id}`}
              busy={busy}
              onPress={() => void run(() => add())}
            />
            {!hasContent && (
              <Text variant="small" muted>
                {t(
                  category?.id === "Media"
                    ? "Images up to 24 MB and MP4 up to 512 MB."
                    : data.features.includes("pptx")
                      ? "PDF or PPTX up to 64 MB, images up to 24 MB and MP4 up to 512 MB."
                      : "PDF up to 64 MB, images up to 24 MB and MP4 up to 512 MB.",
                )}
              </Text>
            )}
            <LinkButton
              ref={linkOrigin}
              inline={hasContent}
              category={category?.id}
              disabled={busy || !!remote.length}
              allowDeck={deckLink}
              choose={() => leave(() => openImport(true))}
            />
          </View>
          {deck && !hasContent && !fileChoice && data.planCategories && item.placeholder !== undefined && (
            <DetailAction
              label={t("Choose from booth library")}
              icon={Books}
              action={() => show("assign")}
              disabled={busy || !!remote.length}
            />
          )}
          {materials &&
            (item.sequenceId ||
              (deck && item.presentation) ||
              (category?.id === "Media" && item.placeholder !== undefined)) && (
              <DetailAction
                label={t(
                  !item.sequenceId && category?.id === "Media"
                    ? "Choose from booth library"
                    : "Slides and videos",
                )}
                icon={!item.sequenceId && category?.id === "Media" ? Books : Rows}
                action={() => arrange()}
                disabled={saving || (!cachedMedia && waitForBooth)}
              />
            )}
        </View>
      )}
      {!action && !!error && <Notice tone="fault">{error}</Notice>}
      {link ? (
        <ImportLink
          origin={action ? undefined : linkOrigin}
          category={category?.id}
          replace={action?.name}
          close={() => openImport(false)}
          attach={(file) => {
            openImport(false);
            select(undefined);
            if ("source" in file)
              void uploads.importFile({ tab, doc: doc.id, item: item.id }, file, flush, action);
            else void run(() => add(action, [file]));
          }}
          select={
            !action && deckLink
              ? (value) => {
                  edit(withItem(doc, item.id, (current) => assign(current, data.presentations, value)));
                  openImport(false);
                  void reload();
                }
              : undefined
          }
        />
      ) : (
        action &&
        (remove ? (
          <Confirm
            exitRef={exit}
            title={t("Remove file?")}
            onConfirm={() => void run(() => discard(action))}
            busy={busy}
            action={t("Remove file")}
            onCancel={() => ask(false)}
          >
            {error ||
              action.name +
                " · " +
                t(
                  data.features.includes("fileRemoval")
                    ? "This removes the file from the card and the booth."
                    : "The booth may keep a downloaded copy.",
                )}
          </Confirm>
        ) : (
          <Sheet
            exitRef={exit}
            title={action.name}
            context={t("File")}
            onDismiss={() => select(undefined)}
            locked={busy}
          >
            <Receipt file={action} />
            <DetailAction
              icon={DownloadSimple}
              label={t("Download")}
              direct
              disabled={!reachable || busy}
              action={() =>
                void run(() => download(endpoint("download", path(action)), action.name, queue.account))
              }
            />
            {allowed && isSelected(action) && (
              <Notice tone="info">{t("Cancel the selection before replacing or removing this file.")}</Notice>
            )}
            {allowed && !isSelected(action) && (
              <>
                <DetailAction
                  icon={UploadSimple}
                  label={t("Replace file")}
                  hint={t("The previous file stays available until myPlan accepts the replacement.")}
                  action={() => void run(() => add(action))}
                  disabled={busy || !!jobs.length || !!remote.length}
                />
                <LinkButton
                  category={category?.id}
                  disabled={busy || !!remote.length}
                  choose={() => leave(() => openImport(true))}
                />
                <DetailAction
                  icon={Trash}
                  label={t("Remove file")}
                  danger
                  direct
                  disabled={!reachable || busy || !!jobs.length || !!remote.length}
                  action={() => leave(() => ask(true))}
                />
              </>
            )}
            {!!error && <Notice tone="fault">{error}</Notice>}
          </Sheet>
        ))
      )}
    </>
  );
}
