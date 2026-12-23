import { useEffect, useRef, useState } from "react";
import { Image, type TextInput, View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { FormatMark, SourceMarks } from "@/components/format-mark";
import { ArrowLeft, ArrowRight, PencilSimple, XCircle } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { Sheet, type SheetSource, useSheetExit } from "@/components/sheet";
import { usePlan } from "@/features/rundowns/edit";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import type { Source } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import { usePageKeys } from "@/platform/keyboard";
import { ApiError, call } from "@/services/api/client";
import type { CanvaPage, CanvaResult, DriveFile, Presentation } from "@/services/api/routes";
import { checkFormat, type ImportFile, pickFiles, size } from "./transfers";

export const publicCanva =
  /^https:\/\/(?:canva\.link\/[\w-]{1,128}|www\.canva\.com\/design\/[\w-]{1,128}\/[\w-]{1,128}\/view)\/?(?:[?#][^\s\\]*)?$/;
type PageProps = {
  pages: CanvaPage[];
  page: number;
  set: (n: number) => void;
  motion: boolean;
  video: (value: boolean) => void;
};
function Pages({ pages, page, set, motion, video }: PageProps) {
  const t = useT();
  const current = pages[page];
  const [input, type] = useState<string>();
  const go = (n: number) => {
    if (n >= 0 && n < pages.length) {
      set(n);
      if (!pages[n].motion) video(false);
    }
    type(undefined);
  };
  const keys = usePageKeys((by) => go(page + by));
  return (
    <View {...keys} style={styles.tight}>
      {current.thumbnail ? (
        <Image
          accessibilityLabel={t("Page {{page}}", { page: page + 1 })}
          source={{ uri: `data:image/jpeg;base64,${current.thumbnail}` }}
          resizeMode="contain"
          style={{ width: "100%", height: 160 }}
        />
      ) : (
        <Text>{t("Preview unavailable")}</Text>
      )}
      {pages.length > 1 && (
        <View style={styles.between}>
          <Button
            label={t("Previous page")}
            icon={ArrowLeft}
            onlyIcon
            disabled={page === 0}
            onPress={() => go(page - 1)}
          />
          <View style={styles.row}>
            <View style={{ width: 64 }}>
              <Field
                label={t("Page")}
                hiddenLabel
                value={input ?? String(page + 1)}
                inputMode="numeric"
                selectTextOnFocus
                maxLength={3}
                onChangeText={type}
                onBlur={() => go(Number(input) - 1)}
                onSubmitEditing={() => go(Number(input) - 1)}
              />
            </View>
            <Text muted>/ {pages.length}</Text>
          </View>
          <Button
            label={t("Next page")}
            icon={ArrowRight}
            onlyIcon
            disabled={page === pages.length - 1}
            onPress={() => go(page + 1)}
          />
        </View>
      )}
      {current.motion && (
        <Choices
          label={t("Announcement format")}
          options={[
            { id: "still", label: t("Poster") },
            { id: "video", label: t("Video") },
          ]}
          value={motion ? "video" : "still"}
          onChange={(choice) => video(choice === "video")}
        />
      )}
      <Text variant="small" muted>
        {motion
          ? `MP4 · ${(current.millis / 1000).toFixed(1)} s · ${t(current.audio ? "Audio track" : "No audio track")}`
          : t("JPG · Final image of this page")}
      </Text>
    </View>
  );
}
export function linkSources(features: string[], category?: string, allowDeck = false) {
  return {
    drive: features.includes("drive"),
    deck: allowDeck && category === "PPT" && (features.includes("canva") || features.includes("serverCanva")),
    media: (category === "PPT" || category === "Media") && features.includes("canvaMedia"),
  };
}
export function LinkButton({
  category,
  choose,
  allowDeck = false,
  disabled = false,
  inline = false,
  ref,
}: {
  category?: string;
  choose: () => void;
  allowDeck?: boolean;
  disabled?: boolean;
  inline?: boolean;
  ref?: SheetSource;
}) {
  const { data, reachable } = usePlan();
  const t = useT();
  const { drive, deck, media } = linkSources(data.features, category, allowDeck);
  const canva = deck || media;
  const label = t(canva ? "Import from Google Drive or Canva" : "Import from Google Drive");
  const unavailable = (drive && !reachable) || disabled;
  if (inline)
    return (
      <Row
        label={label}
        onPress={choose}
        disabled={unavailable}
        ref={ref}
        testID="import-source"
        style={{ paddingHorizontal: 8, maxWidth: "100%", minHeight: 44 }}
      >
        <SourceMarks drive canva={canva} />
        <Text variant="label">{canva ? t("Drive or Canva") : "Google Drive"}</Text>
      </Row>
    );
  return (
    <DetailAction
      ref={ref}
      testID="import-source"
      label={label}
      leading={<SourceMarks drive canva={canva} />}
      hint={!drive && !canva ? t("Choose a file on this device") : undefined}
      disabled={unavailable}
      action={choose}
    />
  );
}
export function ImportLink({
  category,
  close,
  attach,
  select,
  creating = false,
  origin,
  replace,
}: {
  category?: string;
  close: () => void;
  attach: (file: ImportFile | Source) => void;
  select?: (value: Presentation) => void;
  creating?: boolean;
  origin?: SheetSource;
  replace?: string;
}) {
  const { booth, data, reachable, editable } = usePlan();
  const t = useT();
  const support = linkSources(data.features, category, !!select);
  const [help, explain] = useState(false);
  const [exit, leave] = useSheetExit();
  const [picking, choosing] = useState(false);
  const addressField = useRef<React.ComponentRef<typeof TextInput>>(null);
  const { width, scale } = useLayout();
  const [url, setUrl] = useState("");
  const [drive, setDrive] = useState<DriveFile>();
  const [result, canva] = useState<CanvaResult>();
  const [page, jump] = useState(0);
  const [video, motion] = useState(false);
  const [error, report] = useState("");
  const [busy, wait] = useState(false);
  const [single, format] = useState(!support.deck);
  const request = useRef<AbortController | undefined>(undefined);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const link = url.trim();
  const google = /^https:\/\/(?:drive|docs)\.google\.com\//i.test(link);
  const pages = Array.isArray(result?.pages) ? result.pages : undefined;
  const ready = !!drive || !!result?.presentation || !!pages?.length;
  const available = editable && reachable;
  const hasCanva = support.deck || support.media;
  const canPaste = hasCanva || support.drive;
  const viaFiles = !support.drive && (!link || google);
  const id = booth.id;
  async function selectDriveFile() {
    if (picking || busy || !editable) return;
    choosing(true);
    report("");
    try {
      const [file] = await pickFiles(category, data.features, false, creating);
      if (!file) return;
      leave(() => attach(file));
    } catch (e) {
      report(problem(e));
    } finally {
      choosing(false);
    }
  }
  function reset() {
    request.current?.abort();
    clearTimeout(timer.current);
    setDrive(undefined);
    canva(undefined);
    jump(0);
    motion(false);
    wait(false);
    report("");
  }
  useEffect(
    () => () => {
      request.current?.abort();
      clearTimeout(timer.current);
    },
    [],
  );
  async function check(address = link) {
    reset();
    if (!available || !address || (google && !support.drive)) return;
    const controller = new AbortController();
    request.current = controller;
    const { signal } = controller;
    const path = { id };
    wait(true);
    try {
      if (/^https:\/\/(?:drive|docs)\.google\.com\//i.test(address) && support.drive) {
        const meta = await call("drive", { path, signal, body: { link: address } });
        if (signal.aborted) return;
        const slides = /\.(pdf|pptx)$/i.test(meta.name);
        checkFormat(meta.name, category, data.features);
        if (!slides && creating && category === "PPT")
          throw new ApiError(
            422,
            t("Choose a PDF, PPTX or Google Slides file. Add images and videos in Files after saving."),
          );
        setDrive(meta);
      } else {
        if (!support.deck && !support.media) throw new ApiError(422, t("Paste a Google Drive file link."));
        if (!publicCanva.test(address))
          throw new ApiError(
            422,
            t("Use a public view link from Canva. Collaboration links cannot be used."),
          );
        if ((!single && !support.deck) || (single && !support.media))
          throw new ApiError(422, t("Select a supported format."));
        if (!single && !data.features.includes("serverCanva") && !data.confirmed)
          throw new ApiError(409, t("Connect the booth to verify the public link."));
        let result = await call("canva", { path, signal, body: { url: address, media: single } });
        while (result.pending && !signal.aborted) {
          canva(result);
          await new Promise<void>((r) => setTimeout(r, 1500));
          if (signal.aborted) return;
          result = await call("canvaProgress", { path: { id, ticket: result.pending }, signal });
        }
        if (signal.aborted) return;
        if (
          result.error ||
          !(single ? result.id && Array.isArray(result.pages) && result.pages.length : result.presentation)
        )
          throw new ApiError(422, result.error || t("Check the public view link and try again."));
        canva(result);
      }
      focusAction("use-source");
    } catch (e) {
      if (!signal.aborted) report(problem(e));
    } finally {
      if (!signal.aborted) wait(false);
    }
  }
  function chooseFile() {
    if (!available) return;
    if (drive) attach({ name: drive.name, source: { link, version: drive.version } });
    else if (result?.presentation) select?.(result.presentation);
    else if (pages?.[page] && result?.id)
      attach({
        name: `${result.name || "Canva"} · ${page + 1}${video ? ".mp4" : ".jpg"}`,
        source: { package: result.id, page: page + 1, video },
      });
  }
  const checkLabel = !link
    ? t("Check link")
    : google
      ? t("Check access")
      : single
        ? t("Check pages")
        : t("Verify and prepare slides");
  const offline = creating && !data.confirmed && !result?.presentation;
  return (
    <Sheet
      exitRef={exit}
      source={origin}
      title={canPaste ? t("Import link") : "Google Drive"}
      onDismiss={close}
      locked={picking}
    >
      {replace && (
        <Notice>{t("This will replace {{name}} when the new file is ready.", { name: replace })}</Notice>
      )}
      {!ready ? (
        <>
          {canPaste && (
            <Field
              ref={addressField}
              trailing={
                url ? (
                  <Button
                    onlyIcon
                    icon={XCircle}
                    label={t("Clear link")}
                    tone="quiet"
                    testID="clear-link"
                    onPress={() => {
                      reset();
                      setUrl("");
                      addressField.current?.focus();
                    }}
                  />
                ) : null
              }
              labelMark={
                <SourceMarks
                  drive={support.drive && (!link || google)}
                  canva={hasCanva && (!google || !support.drive)}
                />
              }
              label={t(
                support.drive && (support.deck || support.media)
                  ? "Drive or Canva link"
                  : support.drive
                    ? "Google Drive link"
                    : "Canva public view link",
              )}
              testID="import-url"
              inputMode="url"
              value={url}
              autoCapitalize="none"
              autoComplete="off"
              autoCorrect={false}
              placeholder="https://"
              maxLength={2048}
              onChangeText={(v) => {
                reset();
                setUrl(v);
                if (support.drive && /^https:\/\/(?:drive|docs)\.google\.com\//i.test(v.trim()))
                  timer.current = setTimeout(() => void check(v.trim()), 450);
              }}
              onSubmitEditing={() => void check()}
            />
          )}
          {canPaste && !busy && !error && !(google && !support.drive) && (
            <View style={{ gap: 4 }}>
              <Row
                label={t("Sharing settings")}
                accessibilityState={{ expanded: help }}
                onPress={() => explain(!help)}
                style={{ paddingHorizontal: 2 }}
              >
                <Text variant="small" muted style={styles.fill}>
                  {t("Sharing settings")}
                </Text>
                <Disclosure open={help} />
              </Row>
              {help && (
                <Reveal style={styles.tight}>
                  {support.drive && (!link || google) && (
                    <Text muted variant="small">
                      {t(
                        "In Drive, choose Anyone with the link and Viewer. Allow downloads. Google Slides imports as a static PDF.",
                      )}
                    </Text>
                  )}
                  {hasCanva && (!link || !google) && (
                    <Text muted variant="small">
                      {t("In Canva, choose Share, Public view link, then Copy link.")}
                    </Text>
                  )}
                </Reveal>
              )}
            </View>
          )}
          {!google && support.deck && support.media && (
            <Choices
              label={t("Canva format")}
              options={[
                { id: "all", label: t("Presentation") },
                { id: "one", label: t("One page") },
              ]}
              value={single ? "one" : "all"}
              disabled={busy}
              onChange={(key) => format(key === "one")}
            />
          )}
          {!!error && <Notice tone="fault">{error}</Notice>}
          {viaFiles && google && <Notice tone="wait">{t("This server cannot open Drive links.")}</Notice>}
          {viaFiles && (
            <DetailAction
              label={t("Choose a Google Drive file")}
              leading={<FormatMark kind="drive" />}
              hint={t("Select Drive in Files, or download a copy first.")}
              action={() => void selectDriveFile()}
              disabled={picking || !editable}
              testID="drive-picker"
            />
          )}
          {busy ? (
            <View style={styles.tight}>
              <Text accessibilityLiveRegion="polite">
                {google
                  ? t("Checking access and file type…")
                  : result?.total
                    ? t("Preparing pages · {{done}} / {{total}}", {
                        done: result.completed ?? 0,
                        total: result.total,
                      })
                    : t("Checking the public view link…")}
              </Text>
              <Button label={t("Cancel")} onPress={reset} />
            </View>
          ) : (
            !viaFiles &&
            canPaste && (
              <Button
                tone="primary"
                label={error ? t("Check again") : checkLabel}
                disabled={!available || !link}
                onPress={() => void check()}
              />
            )
          )}
        </>
      ) : (
        <>
          <View style={styles.row}>
            <FormatMark kind={drive ? "drive" : "canva"} size={26} />
            <Text variant="label" style={styles.fill}>
              {drive?.name ?? result?.presentation?.name ?? result?.name}
            </Text>
            <Button
              label={t("Change link")}
              icon={width < 355 * scale ? PencilSimple : undefined}
              onlyIcon={width < 355 * scale}
              tone="quiet"
              small
              onPress={() => {
                reset();
                focusAction("import-url", true);
              }}
            />
          </View>
          {drive && (
            <Notice tone="ok">
              {[
                t("Access verified"),
                drive.export ? t("Google Slides · Static PDF") : size(drive.bytes),
                t("Imports a copy"),
              ].join(" · ")}
            </Notice>
          )}
          {pages && <Pages pages={pages} page={page} set={jump} motion={video} video={motion} />}
          {result?.presentation && (
            <>
              <Text>
                {t(result.presentation.syncing ? "Ready on server" : "Saved in myPresenter")} ·{" "}
                {t(Number(result.pages) === 1 ? "1 slide" : "{{count}} slides", {
                  count: Number(result.pages),
                })}
                {!!result.clips && (
                  <> · {t(result.clips === 1 ? "1 clip" : "{{count}} clips", { count: result.clips })}</>
                )}
              </Text>
              {result.presentation.syncing && (
                <Text>{t("The booth downloads the slides when it reconnects.")}</Text>
              )}
              {!!result.review?.length && (
                <Notice tone="wait">
                  {t("Review steps {{steps}} at the booth.", { steps: result.review.join(", ") })}
                </Notice>
              )}
            </>
          )}
          {offline && (
            <Notice tone="wait">
              {t("myPlan will save the file. The booth will download it when it reconnects.")}
            </Notice>
          )}
          <Button
            testID="use-source"
            tone="primary"
            label={t(
              result?.presentation
                ? "Use presentation"
                : creating
                  ? "Use file"
                  : replace
                    ? "Replace file"
                    : video
                      ? "Attach video"
                      : pages
                        ? "Attach poster"
                        : "Attach file",
            )}
            disabled={!available}
            onPress={() => {
              if (available && ready) leave(chooseFile);
            }}
          />
        </>
      )}
    </Sheet>
  );
}
