import * as Clipboard from "expo-clipboard";
import { useState } from "react";
import { View } from "react-native";
import QRCode from "react-native-qrcode-svg";
import { Button, Notice, styles, Text } from "@/components/controls";
import { FileMark, FormatMark } from "@/components/format-mark";
import { Check, Copy, Timer } from "@/components/icons";
import { Confirm, Sheet } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { call } from "@/services/api/client";
import type { Invite, Speaker, SpeakerPart } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { assign, usePlan } from "../rundowns/edit";
import { canChangeLink, withItem } from "../rundowns/model";

export function useInvitationStatus(speaker?: Speaker) {
  const t = useT();
  const batch = speaker?.upload;
  if (speaker?.locked) return t("Standby · Uploads locked");
  if (batch) {
    if (batch.failed) return t("Ask the speaker for a new file.");
    if (batch.received.length < batch.total)
      return t("Receiving material · {{done}} / {{total}}", {
        done: batch.received.length,
        total: batch.total,
      });
    return batch.checked == null
      ? t("Checking material")
      : t("Checking material · {{done}} / {{total}}", { done: batch.checked, total: batch.total });
  }
  if (speaker?.orderPending) return t("Slide order pending");
  const requested = speaker?.files.find((f) => f.after != null && !f.reference && !f.placed);
  if (requested)
    return requested.after
      ? t("Video requested after slide {{n}}", { n: requested.after })
      : t("Choose a video position");
  if (speaker?.files.some((f) => !f.arrived)) return t("Waiting for the booth");
  if (speaker?.assigned) return t("Presentation selected");
  if (speaker?.canva || speaker?.files.length) return t("Material received");
  return speaker ? t("Waiting for material") : "";
}

export function SpeakerLink() {
  const {
    active,
    booth,
    data,
    doc,
    edit,
    editable,
    job,
    live,
    pending,
    reachable,
    reload,
    section,
    leavePanel,
    show,
    switchPane,
    title,
  } = usePlan();
  const t = useT();
  const [link, setLink] = useState<Invite & { copied: boolean }>();
  const [confirm, ask] = useState<string>();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const speaker = data.speakers.find((s) => s.document === doc.id && s.item === active?.id);
  const status = useInvitationStatus(speaker);
  if (!active || !section) return null;
  const path = { id: booth.id, doc: doc.id, item: active.id };
  const locked = live || speaker?.locked;
  const disabled = !reachable || !editable || !!job || !!pending || !!locked;
  const canva = speaker?.canva;
  const minutes = speaker?.minutes;
  const code = speaker?.code;
  // Use the presenter host, which can differ from the PIC web/API host.
  // Older gateways still return the full address when creating a link.
  const url =
    code && data.speakerOrigin
      ? `${data.speakerOrigin}/${code}`
      : code && link?.code === code
        ? link.url
        : undefined;
  const copied = url && url === link?.url && link.copied;
  async function copy(invite: Invite) {
    const copied = await Clipboard.setStringAsync(invite.url).catch(() => false);
    setLink({ ...invite, copied });
  }
  async function change(action: "copy" | "close" | SpeakerPart) {
    if (busy || disabled) return;
    setBusy(true);
    setError("");
    try {
      if (action === "copy") {
        await copy(await call("invite", { path }));
      } else if (action === "close") {
        if (!code || confirm !== code) return;
        await call("closeInvite", { path, header: { "If-Match": code } });
        setLink(undefined);
      } else {
        await call("speakerReference", {
          path,
          body: { version: action.version, reference: !action.reference },
        });
      }
    } catch (e) {
      setError(problem(e));
    } finally {
      await reload();
      setBusy(false);
      if (action === "close") leavePanel(() => ask(undefined));
    }
  }
  function files() {
    switchPane("materials");
    show("");
  }
  if (confirm && confirm === code && !disabled)
    return (
      <Confirm
        title={t("Disable this speaker link?")}
        action={t("Disable link")}
        busy={busy}
        onCancel={() => ask(undefined)}
        onConfirm={() => void change("close")}
      >
        {t("The link will stop working. The files will stay on this card.")}
      </Confirm>
    );
  return (
    <Sheet title={t("Speaker link")} onDismiss={() => show("")} locked={busy}>
      <View style={styles.tight}>
        <Text variant="subheading">
          {active.speaker && active.speaker !== title ? `${title} · ${active.speaker}` : title}
        </Text>
        <Text variant={url ? "small" : "body"} muted={!!url}>
          {locked
            ? t("The remote works only while this card is Live.")
            : url
              ? t("Share this link only with the speaker.")
              : t(
                  "Share this link only with the speaker. They can upload files, rehearse and control their slides. Uploads stop when the service goes Live.",
                )}
        </Text>
      </View>
      {!!status && <Notice tone={locked ? "wait" : "info"}>{status}</Notice>}
      {url && (
        <View style={[styles.tight, { alignItems: "center" }]}>
          <View
            accessible
            accessibilityRole="image"
            accessibilityLabel={t("QR code for the speaker link")}
            style={{ padding: 14, backgroundColor: "#fff" }}
          >
            <QRCode size={176} value={url} />
          </View>
          <Text selectable variant="label">
            {url}
          </Text>
          {link?.url === url && !copied && (
            <Text muted variant="small">
              {t("Select the link to copy it.")}
            </Text>
          )}
        </View>
      )}
      {(!locked || !!url) && (
        <Button
          tone="primary"
          label={t(copied ? "Link copied" : code ? "Copy speaker link" : "Create and copy link")}
          icon={copied ? Check : Copy}
          busy={busy}
          disabled={url ? !reachable : disabled}
          onPress={() => (code && url ? void copy({ code, url }) : void change("copy"))}
        />
      )}
      {!code && !locked && !!(job || pending) && (
        <Text muted variant="small" accessibilityLiveRegion="polite">
          {t("Wait for the booth to save this card before creating a link.")}
        </Text>
      )}
      {!!error && <Notice tone="fault">{error}</Notice>}
      {canva && active.presentation?.presentationId !== canva.id && (
        <View style={styles.tight}>
          <View style={styles.row}>
            <FormatMark kind="canva" />
            <Text variant="label" style={styles.fill}>
              {canva.name}
            </Text>
          </View>
          {active.placeholder !== undefined && canChangeLink(active) ? (
            <Button
              label={t("Use Canva on this card")}
              disabled={disabled || canva.check.state === "error"}
              onPress={() => {
                edit(
                  withItem(doc, active.id, (item) =>
                    assign(item, data.presentations, {
                      id: canva.id,
                      name: canva.name,
                      library: "PPT",
                      syncing: true,
                    }),
                  ),
                );
                files();
              }}
            />
          ) : (
            <Text>{t("Review the current slides before replacing the presentation.")}</Text>
          )}
        </View>
      )}
      {speaker?.files
        .filter((f) => f.after != null)
        .map((f) => (
          <View key={f.version} style={styles.tight}>
            <View style={styles.row}>
              <FileMark name={f.name} />
              <Text variant="label" style={styles.fill}>
                {f.name}
              </Text>
            </View>
            <Text tone={f.arrived ? color.good : color.wait}>
              {t(f.arrived ? "Received at booth" : "Waiting for the booth")} ·{" "}
              {f.placed
                ? t("In presentation")
                : f.reference
                  ? t("Reference only")
                  : f.after
                    ? t("Requested after slide {{n}}", { n: f.after })
                    : t("Choose a slide in Slides and videos")}
            </Text>
            {!f.placed && (
              <Button
                disabled={busy || disabled}
                label={t(f.reference ? "Include in presentation" : "Keep for reference only")}
                onPress={() => void change(f)}
              />
            )}
          </View>
        ))}
      {!!speaker?.files.length && <Button label={t("Review files")} onPress={files} />}
      {!!minutes && (data.planProtocol ?? 0) >= 56 && minutes * 60 !== section.media?.stageTimerSeconds && (
        <Button
          icon={Timer}
          disabled={disabled || busy}
          label={t("Set Stage timer to {{minutes}} min", { minutes })}
          onPress={() => {
            edit({
              ...doc,
              segments: doc.segments.map((s) =>
                s.id === section.id ? { ...s, media: { ...s.media, stageTimerSeconds: minutes * 60 } } : s,
              ),
            });
            show("");
          }}
        />
      )}
      {!!code && !locked && (
        <Button
          label={t("Disable speaker link")}
          tone="quiet"
          onPress={() => leavePanel(() => ask(code))}
          disabled={busy || disabled}
        />
      )}
    </Sheet>
  );
}
