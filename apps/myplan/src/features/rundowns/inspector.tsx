import { Children, type ReactNode, useLayoutEffect, useState } from "react";
import { ScrollView, View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { FormatMark } from "@/components/format-mark";
import {
  ArrowRight,
  BookOpen,
  Books,
  CaretDown,
  DotsThree,
  Eye,
  ListNumbers,
  MicrophoneStage,
  PushPin,
  Rows,
  TextAlignLeft,
  Trash,
  UploadSimple,
  X,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet } from "@/components/sheet";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import type { Item } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { CardFiles } from "../attachments/card-files";
import { useTransfers } from "../attachments/provider";
import { SungLanguage } from "../library/language-picker";
import { guess } from "../library/lyric-lines";
import { LyricAction, useLyricDraft } from "../library/lyrics";
import { useInvitationStatus } from "../speakers/speaker-link";
import { CardField } from "./card-field";
import { CategoryMark } from "./category-mark";
import { usePlan } from "./edit";
import { QuickHelp } from "./help";
import { EndEstimate } from "./minute-field";
import {
  attachmentsFor,
  canChangeLink,
  canReadSlides,
  canSearchBible,
  canvaStatus,
  categoryOf,
  details,
  hasLibraryItems,
  insertionLabel,
  itemLabels,
  itemType,
  locked,
  speakerFields,
} from "./model";
import { conflictLabel, SaveStatus } from "./save-status";

function LinkedSong({
  item,
  id,
  replace,
  readOnly,
}: {
  item: Item;
  id: string;
  replace: boolean;
  readOnly: boolean;
}) {
  const { show, reachable, data, title } = usePlan();
  const entry = data.presentations.find((p) => p.id === id);
  const name = entry?.name || item.presentation?.name || title;
  const lyrics = data.confirmed || !!entry?.savedLyrics;
  const slides = canReadSlides(data, id);
  const t = useT();
  const { width, split, scale } = useLayout();
  const draft = useLyricDraft(item.id, id, readOnly);
  const room = (split ? 321 : width - 56) / scale;
  const stacked = room < 235;
  const actions = [
    ...(lyrics
      ? [
          {
            id: "lyrics" as const,
            text: t("Lyrics"),
            label: t(draft?.label ?? (readOnly ? "Read lyrics" : "Open lyrics")),
            icon: TextAlignLeft,
          },
        ]
      : []),
    { id: "order" as const, text: t("Song order"), label: t("Song order"), icon: ListNumbers },
    { id: "preview" as const, text: t("Preview"), label: t("Preview"), icon: Eye },
  ];
  return (
    <View testID="linked-song" style={{ gap: 6, marginBottom: 6 }}>
      <View style={[styles.row, { gap: 8 }, stacked && { flexWrap: "wrap" }]}>
        {!stacked && <CategoryMark kind="song" />}
        <View style={stacked ? styles.shrink : styles.fill}>
          <Text variant="caption" muted>
            {t("Linked song")}
          </Text>
          <Text variant="item">{name}</Text>
          {draft && (
            <Text variant="small" tone={color.brand}>
              {t("Draft on this device")}
              {draft.name && draft.name !== name ? ` · ${draft.name}` : ""}
            </Text>
          )}
        </View>
        {replace && (
          <Row
            testID="assignment-return"
            label={t("Change song")}
            onPress={() => show("assign")}
            style={{ paddingHorizontal: 6 }}
          >
            <Text variant="label" tone={color.brand}>
              {t("Change song")}
            </Text>
          </Row>
        )}
      </View>
      <View
        style={{ flexDirection: stacked ? "column" : "row", borderRadius: 12, backgroundColor: color.panel }}
      >
        {actions.map(({ id, icon: Icon, text, label }) => (
          <Row
            key={id}
            label={label}
            testID={`song-action-${id}`}
            onPress={() => show(id)}
            disabled={!reachable || (!slides && !lyrics)}
            style={{
              ...(!stacked && { flex: 1 }),
              paddingHorizontal: stacked ? 12 : 3,
              gap: 4,
              justifyContent: stacked ? "flex-start" : "center",
            }}
          >
            {(room >= 320 || stacked) && <Icon size={18} color={color.brand} />}
            <Text variant="label" style={styles.shrink}>
              {text}
            </Text>
          </Row>
        ))}
      </View>
    </View>
  );
}

// A card's optional rows. Without any, an empty group would add a second gap above the note.
function OptionalRows({ children }: { children: ReactNode }) {
  return Children.toArray(children).length > 0 ? <View style={{ gap: 2 }}>{children}</View> : null;
}

function InspectorFields({ item }: { item: Item }) {
  const {
    editable,
    live,
    data,
    doc,
    title,
    patch,
    tab,
    cards,
    show,
    section,
    reachable,
    arrange,
    job,
    pending,
    cachedMedia,
    fileChoice,
    switchPane,
    split,
  } = usePlan();
  const t = useT();
  const readOnly = !editable || locked(item);
  const category = categoryOf(item, data.presentations);
  const type = itemType(item, data.presentations);
  const linked = item.presentation?.presentationId;
  const entry = linked ? data.presentations.find((p) => p.id === linked) : undefined;
  const songId = type === "song" ? linked : undefined;
  const sync = canvaStatus(data, linked);
  const preview = reachable && canReadSlides(data, linked);
  const supportsText = (data.planProtocol ?? 0) >= 42;
  const titleHint = item.placeholder == null ? item.presentation?.name : undefined;
  const hasIssues = ((job?.comparison ?? pending)?.conflicts ?? []).filter((c) =>
    c.key.startsWith(`card/${item.id}/`),
  );
  const [noteHint, showNoteHint] = useState(false);
  const reference = cards.find((c) => c.id === item.placement?.anchorItemId);
  const canChoose =
    !fileChoice &&
    !readOnly &&
    data.planCategories &&
    category &&
    hasLibraryItems(category.id) &&
    canChangeLink(item);
  const canCategorize =
    !fileChoice &&
    !readOnly &&
    data.planCategories &&
    item.placeholder !== undefined &&
    !item.liturgyText?.trim();
  const root =
    !item.sequenceId ||
    section?.items?.find((i) => i.sequenceId === item.sequenceId && i.presentation)?.id === item.id;
  const speaker = data.speakers.find((s) => s.document === doc.id && s.item === item.id);
  const invitation = useInvitationStatus(speaker);
  const { scale } = useLayout();
  return (
    <>
      {fileChoice && (
        <DetailAction
          icon={Rows}
          label={fileChoice.name}
          hint={t(fileChoice.issue ? "Review the file selection" : "Selected for this card")}
          action={() => switchPane("materials")}
        />
      )}
      {!!hasIssues.length && (
        <Notice tone="wait" action={<Button label={t("Review changes")} onPress={() => show("compare")} />}>
          {hasIssues.map((c) => conflictLabel(c.label, t)).join(" · ")}
        </Notice>
      )}
      {locked(item) && <Notice>{t("This card belongs to the template.")}</Notice>}
      {canCategorize ? (
        <Row
          label={t("Card type")}
          accessibilityHint={t(category?.label ?? "Choose category")}
          onPress={() => show("category")}
        >
          <CategoryMark kind={type} />
          <Text variant="label">{t(category?.label ?? "Choose category")}</Text>
          <CaretDown size={15} color={color.muted} />
        </Row>
      ) : (
        !songId && (
          <View style={styles.row}>
            <CategoryMark kind={type} />
            <Text muted variant="small" style={styles.fill}>
              {t(category?.label ?? itemLabels[type])}
            </Text>
          </View>
        )
      )}
      <View style={[styles.wrap, { gap: 10, alignItems: "flex-start" }]}>
        <View style={{ flexGrow: 1, flexBasis: 158 * scale, maxWidth: "100%" }}>
          <CardField
            item={item}
            field="title"
            helper={!songId && !canChoose && titleHint && titleHint !== title ? titleHint : undefined}
          />
        </View>
        <CardField item={item} field="duration" />
      </View>
      {/* Under the duration it sums up. Beside the rundown, its header already shows this. */}
      {tab === "rundowns" && editable && !split && <EndEstimate timing={details(doc)} />}
      {item.laptop !== undefined && (
        <Text muted variant="small">
          {t("At the church, the operator gives the speaker a code to connect the laptop.")}
        </Text>
      )}
      {(category?.id === "PPT" || item.laptop !== undefined) &&
        (speakerFields(data) || !!item.speaker || !!item.topic) && (
          <View style={{ gap: 10 }}>
            {(["speaker", "topic"] as const).map((key) => (
              <Field
                key={key}
                inlineEdit
                label={t(key === "speaker" ? "Speaker name" : "Talk title or topic")}
                value={item[key] ?? ""}
                testID={key}
                editable={!readOnly && speakerFields(data)}
                maxLength={160}
                onChangeText={(value) => patch({ [key]: value })}
              />
            ))}
          </View>
        )}
      <OptionalRows>
        {sync && (
          <View style={styles.row}>
            <FormatMark kind="canva" />
            <Text variant="small" muted style={styles.fill}>
              Canva · {sync}
            </Text>
          </View>
        )}
        {!readOnly &&
          !fileChoice &&
          item.placeholder !== undefined &&
          (category?.id === "PPT" || category?.id === "Media") && (
            <DetailAction
              icon={UploadSimple}
              label={t(attachmentsFor(data, doc, item).length ? "Review files" : "Upload or import files")}
              action={() => {
                switchPane("materials");
                focusAction("attach", true);
              }}
            />
          )}
        {!readOnly &&
          data.features.includes("planMaterials") &&
          (item.sequenceId ||
            (category?.id === "PPT" && linked) ||
            (category?.id === "Media" && item.placeholder !== undefined)) && (
            <DetailAction
              icon={!item.sequenceId && category?.id === "Media" ? Books : Rows}
              label={t(
                !item.sequenceId && category?.id === "Media"
                  ? "Choose from booth library"
                  : "Slides and videos",
              )}
              hint={
                speaker?.target && linked && speaker.target !== linked
                  ? t("Review the new slides")
                  : category?.id === "PPT" && linked
                    ? t("Insert a video after a slide")
                    : undefined
              }
              action={() => arrange()}
              disabled={!reachable || (!cachedMedia && (!data.confirmed || !!pending))}
            />
          )}
        {entry?.queued && !pending && !entry.libraryIssue && (
          <Text variant="small" muted accessibilityLiveRegion="polite">
            {t("Saved in myPlan · Waiting for the booth")}
          </Text>
        )}
        {entry?.libraryIssue && (
          <Notice tone="wait">
            {t(
              type === "song"
                ? "Open lyrics to review the pending change."
                : "The booth could not load this passage. Check the translation in myPresenter.",
            )}
          </Notice>
        )}
        {songId && (
          <LinkedSong
            item={item}
            id={songId}
            replace={!!canChoose}
            readOnly={readOnly && !entry?.libraryIssue}
          />
        )}
        {category?.id === "Ayat" && canChoose && (
          <DetailAction
            icon={BookOpen}
            label={t("Choose passage")}
            action={() => show("passage")}
            disabled={!reachable || !canSearchBible(data)}
          />
        )}
        {!songId && canChoose && (
          <DetailAction
            testID="assignment-return"
            label={t(linked ? "Change booth library item" : "Choose from booth library")}
            hint={item.presentation?.name}
            icon={Books}
            action={() => show("assign")}
          />
        )}
        {linked && !songId && (
          <DetailAction label={t("Preview")} icon={Eye} action={() => show("preview")} disabled={!preview} />
        )}
        {type === "song" && !linked && canChoose && (
          <LyricAction newFor={item.id} open={() => show("lyrics")} />
        )}
        {category?.id === "Song" && (supportsText || !!item.sungLanguage) && (
          <SungLanguage
            value={
              item.sungLanguage ||
              guess(entry?.name || item.presentation?.name || item.placeholder || "", data.planProtocol)
            }
            change={
              readOnly || !supportsText
                ? undefined
                : (sungLanguage) => {
                    if (item.sungLanguage !== sungLanguage) patch({ sungLanguage, libraryCategory: "Song" });
                  }
            }
          />
        )}
        {tab === "rundowns" &&
          root &&
          category?.id === "PPT" &&
          !locked(item) &&
          !doc.archived &&
          (!live || speaker) && (
            <DetailAction
              icon={MicrophoneStage}
              label={t("Speaker link")}
              hint={invitation}
              action={() => show("speaker")}
              disabled={!reachable}
            />
          )}
      </OptionalRows>
      {category?.id === "Liturgi" && (supportsText || !!item.liturgyText) && (
        <Field
          inlineEdit
          label={t("Reading text")}
          multiline
          value={item.liturgyText ?? ""}
          placeholder={t("Paste the prayer, creed or responses")}
          editable={!readOnly && supportsText}
          maxLength={20000}
          onChangeText={(liturgyText) => patch({ liturgyText })}
        />
      )}
      <Field
        inlineEdit
        label={t("Operator note")}
        value={item.operatorNote ?? ""}
        testID="operator-note"
        multiline
        editable={!readOnly}
        style={{ minHeight: 72 }}
        // Keep the sheet stationary when a tap moves focus from the note to a choice.
        onFocus={() => showNoteHint(true)}
        maxLength={4000}
        onChangeText={(operatorNote) => patch({ operatorNote })}
        placeholder={t("What should the operator prepare?")}
        helper={
          noteHint ? t("Visible to the team. This text does not appear on the audience screen.") : undefined
        }
      />
      {item.placement && (
        <DetailAction
          icon={PushPin}
          label={t("File placement note")}
          action={() => show("placement")}
          hint={insertionLabel(item.placement, reference, data.presentations)}
        />
      )}
    </>
  );
}
export function CardActions() {
  const { editable, live, doc, active, title, section, add, show } = usePlan();
  const t = useT();
  const uploads = useTransfers();
  const uploading =
    uploads.jobs.some((j) => j.doc === doc.id && j.item === active?.id) ||
    [...uploads.imports].some((j) => j.doc === doc.id && j.item === active?.id);
  const writable = !!active && !locked(active) && editable && !live;
  return (
    <Sheet title={title} context={t("Card actions")} onDismiss={() => show("")}>
      {writable ? (
        <View style={{ gap: 2 }}>
          <DetailAction icon={Rows} label={t("Move card")} action={() => show("move")} />
          <DetailAction icon={ArrowRight} label={t("Add after")} action={() => add(section, active.id)} />
          <View style={styles.line} />
          <DetailAction
            icon={Trash}
            label={t("Remove card")}
            danger
            disabled={uploading}
            action={() => show("remove")}
          />
        </View>
      ) : (
        <Notice tone="wait">{t("Read only")}</Notice>
      )}
    </Sheet>
  );
}
function Content({ item }: { item: Item }) {
  const { pane, switchPane, data, doc, split } = usePlan();
  const t = useT();
  const count = attachmentsFor(data, doc, item).length;
  return (
    <>
      <Choices
        fill
        label={t("Card details and files")}
        value={pane}
        onChange={switchPane}
        options={[
          { id: "details", label: t("Details") },
          { id: "materials", label: t("Files") + (count ? ` · ${count}` : "") },
        ]}
      />
      {!split && <SaveStatus mode="alert" brief={pane === "materials" && count > 0} />}
      <Reveal key={pane} style={styles.stack}>
        {pane === "details" ? <InspectorFields item={item} /> : <CardFiles item={item} />}
      </Reveal>
    </>
  );
}
export function Inspector() {
  const { active, data, close, split, title, inspecting, selectedRow, pane, panel, editable, live, show } =
    usePlan();
  const t = useT();
  const linkedSong =
    pane === "details" && active?.presentation && itemType(active, data.presentations) === "song";
  const heading = linkedSong ? t("Song card") : title;
  const menu =
    active && editable && !live && !locked(active) ? (
      <Button
        onlyIcon
        tone="quiet"
        icon={DotsThree}
        label={t("Card actions")}
        onPress={() => show("card-actions")}
      />
    ) : undefined;
  // A shortcut can open a picker and select its card together. Present
  // the inspector on return instead of mounting two native sheets at once.
  const [deferSheet, defer] = useState(split || !inspecting);
  useLayoutEffect(() => {
    if (split || !panel) defer(split || !inspecting);
  }, [split, panel, inspecting]);
  if (!split)
    return active && inspecting && !deferSheet ? (
      <Sheet
        source={selectedRow}
        action={menu}
        context={t("Card details")}
        titleInBody={pane === "details"}
        title={heading}
        status={
          <SaveStatus
            mode="inline"
            autosave={pane === "details" && editable && !locked(active)}
            brief={pane !== "materials"}
          />
        }
        onDismiss={close}
      >
        <Content item={active} key={active.id} />
      </Sheet>
    ) : null;
  // Keep a long destination in the scrolling panel, where the whole title
  // stays available without pushing the attachment actions off the screen.
  const longTitle = heading.includes("\n") || heading.length > 32;
  const name = active && !longTitle ? heading : t("Card details");
  return (
    <View
      style={{
        width: "37%",
        minWidth: 365,
        maxWidth: 478,
        borderLeftWidth: 1,
        borderColor: color.line,
        backgroundColor: color.faint,
      }}
    >
      <View style={[styles.between, { paddingHorizontal: 22, paddingTop: 24, paddingBottom: 14 }]}>
        <Text variant="heading" accessibilityRole="header" style={styles.fill}>
          {name}
        </Text>
        {active && (
          <View style={styles.row}>
            {menu}
            <Button icon={X} label={t("Close details")} onlyIcon tone="quiet" small onPress={close} />
          </View>
        )}
      </View>
      {active ? (
        <ScrollView
          key={active.id}
          style={styles.fill}
          keyboardShouldPersistTaps="handled"
          contentContainerStyle={[styles.stack, { paddingHorizontal: 22, paddingBottom: 32 }]}
        >
          {longTitle && pane === "materials" && (
            <Text selectable variant="subheading">
              {title}
            </Text>
          )}
          <Content item={active} />
        </ScrollView>
      ) : (
        <ScrollView contentContainerStyle={[styles.stack, { paddingHorizontal: 22, paddingBottom: 24 }]}>
          <Text muted>{t("Select a card")}</Text>
          <View style={styles.line} />
          <QuickHelp />
        </ScrollView>
      )}
    </View>
  );
}
