import { useEffect, useState } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { FormatMark, fileFormat } from "@/components/format-mark";
import {
  BookOpen,
  Books,
  Check,
  File,
  Laptop,
  PencilSimple,
  UploadSimple,
  XCircle,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { Sheet } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import type { Source } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import type { Item, Presentation } from "@/services/api/routes";
import { useCheckpoint } from "@/services/sync/checkpoints";
import { uid } from "@/services/sync/keys";
import { color } from "@/theme/tokens";
import { transferName } from "../attachments/activity";
import { ImportLink, LinkButton } from "../attachments/import-link";
import { useTransfers } from "../attachments/provider";
import { type ImportFile, pickFiles, size } from "../attachments/transfers";
import { SungLanguage } from "../library/language-picker";
import { guess } from "../library/lyric-lines";
import { LyricAction, Lyrics } from "../library/lyrics";
import { BibleSearch } from "../library/passage";
import { LibraryPicker } from "../library/picker";
import { CategoryMark } from "./category-mark";
import { CheckpointNotice } from "./document-forms";
import { SharedTitle, type Transition, useTitleTransition } from "./document-title";
import { insertCards, usePlan } from "./edit";
import { MinuteField } from "./minute-field";
import {
  canSearchBible,
  categories,
  durationError,
  hasLibraryItems,
  type ItemDraft,
  type LibraryCategory,
  laptopCards,
  parseDuration,
  restoredMinutes,
  speakerFields,
} from "./model";
import type { CardForm, FormCopy } from "./recovery";

function Categories({
  selected,
  onSelect,
  travel,
}: {
  selected?: string;
  travel?: Transition;
  onSelect: (key: LibraryCategory) => void;
}) {
  const t = useT();
  return (
    <View style={styles.tight}>
      {categories.map(({ id, label, hint, icon }) => {
        const title = <Text variant="label">{t(label)}</Text>;
        return (
          <Row label={t(label)} onPress={() => onSelect(id)} key={id} selected={id === selected}>
            <CategoryMark kind={icon} />
            <View style={styles.fill}>
              {travel ? (
                <SharedTitle id={id} travel={travel}>
                  {title}
                </SharedTitle>
              ) : (
                title
              )}
              <Text muted variant="small">
                {t(hint)}
              </Text>
            </View>
            {id === selected && <Check size={19} />}
          </Row>
        );
      })}
    </View>
  );
}
export function Category() {
  const t = useT();
  const { active, show, patch } = usePlan();
  const close = () => show("");
  return (
    <Sheet title={t("Card type")} onDismiss={close}>
      <Categories
        selected={active?.libraryCategory}
        onSelect={(libraryCategory) => {
          if (
            active?.placeholder !== undefined &&
            !active.liturgyText?.trim() &&
            libraryCategory !== active.libraryCategory
          ) {
            patch({ libraryCategory, ...(active.sungLanguage ? { sungLanguage: "" as const } : {}) });
          }
          close();
        }}
      />
    </Sheet>
  );
}
const blank: ItemDraft = { category: "", title: "", duration: "", notes: "" };
export function AddCard({ copy, dismiss }: { copy?: FormCopy; dismiss: () => void }) {
  const {
    tab,
    doc,
    anchor,
    target,
    cards,
    editable,
    edit,
    choose,
    receive,
    data,
    flush,
    reachable,
    leavePanel,
  } = usePlan();
  const uploads = useTransfers();
  const { width, scale } = useLayout();
  const [files, setFiles] = useState<ImportFile | Source[]>();
  const [picking, setPicking] = useState(false);
  const [error, report] = useState("");
  const first = Array.isArray(files) ? files[0] : files;
  const fileTitle = first?.name.replace(/\.[^.]+$/, "").slice(0, 160);
  const chosenFormat =
    first && ("source" in first ? ("link" in first.source ? "drive" : "canva") : fileFormat(first.name));
  const t = useT();
  const section = target ?? doc.segments.at(-1);
  const checkpoint = useCheckpoint(data.draftKey, "form", copy);
  const [draft, set] = useState<ItemDraft>(() =>
    copy?.value.form === "add" && copy.value.item
      ? { ...copy.value.item, duration: restoredMinutes(copy.value.item.duration ?? "") }
      : blank,
  );
  const travel = useTitleTransition();
  const [choosing, select] = useState(false);
  const [details, expand] = useState(!!(draft.duration || draft.notes));
  useEffect(() => {
    if (files) focusAction("remove-source", true);
  }, [files]);
  const [source, browse] = useState<"library" | "passage" | "song" | "link">();
  const category = categories.find((c) => c.id === draft.category);
  const deck = category?.id === "PPT";
  const media = category?.id === "Media";
  const pptx = data.features.includes("pptx");
  const customTitle = draft.title === (fileTitle ?? draft.linked?.name) ? "" : draft.title;
  function update(change: Partial<ItemDraft>) {
    const item = { ...draft, ...change };
    set(item);
    const form: CardForm = {
      form: "add",
      title: item.title,
      document: doc.id,
      revision: doc.revision,
      tab,
      segment: section?.id,
      anchor,
      item,
    };
    checkpoint.save(form);
  }
  function pick(id: LibraryCategory) {
    travel.depart(id, true);
    if (id !== draft.category) {
      setFiles(undefined);
      report("");
      update({
        category: id,
        linked: undefined,
        groupOrder: undefined,
        sungLanguage: undefined,
        detectedLanguage: undefined,
        reference: "",
        title: customTitle,
      });
    }
    select(false);
    focusAction(
      id === "PPT" || id === "Media"
        ? "card-source"
        : id === "Ayat" && reachable && canSearchBible(data)
          ? "choose-passage"
          : hasLibraryItems(id)
            ? "booth-library"
            : "new-card-title",
      true,
      "card-type",
    );
  }
  function attach(value: ImportFile | Source[]) {
    const file = Array.isArray(value) ? value[0] : value;
    if (!file) return;
    report("");
    setFiles(value);
    browse(undefined);
    update({
      linked: undefined,
      groupOrder: undefined,
      list: undefined,
      title: customTitle.trim() || file.name.replace(/\.[^.]+$/, "").slice(0, 160),
    });
  }
  async function fromDevice() {
    setPicking(true);
    report("");
    try {
      const chosen = await pickFiles(
        category?.id,
        data.features,
        deck && data.features.includes("planMaterials"),
        true,
      );
      if (source === "library")
        leavePanel(() => {
          browse(undefined);
          attach(chosen);
        });
      else attach(chosen);
    } catch (e) {
      if (source === "library") leavePanel(() => browse(undefined));
      report(problem(e));
    } finally {
      setPicking(false);
    }
  }
  function done() {
    void checkpoint.clear();
    dismiss();
  }
  function link(value?: Presentation, groupOrder?: string[], sungLanguage?: Item["sungLanguage"]) {
    setFiles(undefined);
    report("");
    update({
      title: customTitle.trim() ? customTitle : (value?.name ?? ""),
      linked: value,
      groupOrder,
      detectedLanguage: sungLanguage,
      reference: undefined,
      list: undefined,
    });
    browse(undefined);
  }
  const titles = (draft.list ?? draft.title)
    .split(/\r\n?|\n/)
    .map((s) => (draft.list ? s.trim().replace(/^(?:[•*-]|\d{1,4}[.)])\s+/, "") : s.trim()))
    .filter(Boolean);
  const multiple = titles.length > 1;
  const seconds = parseDuration(draft.duration);
  const useFor =
    files &&
    (!Array.isArray(files) || files.length === 1) &&
    !multiple &&
    (category?.id === "PPT" || category?.id === "Media") &&
    data.features.includes("planMaterials") &&
    data.placements !== undefined &&
    data.epoch
      ? ({ category: category.id, epoch: data.epoch } as const)
      : undefined;
  const song = category?.id === "Song" && data.planCategories && (data.planProtocol ?? 0) >= 42;
  const language =
    draft.sungLanguage ||
    draft.detectedLanguage ||
    guess(draft.linked?.name || draft.title, data.planProtocol);
  const reading = category?.id === "Liturgi" && (data.planProtocol ?? 0) >= 42;
  const talk = deck && !multiple && speakerFields(data);
  // The speaker brings the slides on a laptop: no file and no library link.
  const laptop = deck && !multiple && !draft.linked && !files && !!draft.laptop && laptopCards(data);
  const invalid = titles.some((title) => title.length > 160)
    ? t("Use up to 160 characters for each title.")
    : cards.length + titles.length > 1200
      ? t("Keep the total at or below 1,200 cards.")
      : category && !data.planCategories && !draft.linked && category.id !== "Teks rundown"
        ? t("Update myPresenter at the booth to use card categories.")
        : "";
  function submit() {
    if (!editable || invalid || !titles.length || !category || !section || Number.isNaN(seconds)) return;
    const source = multiple ? undefined : draft.linked;
    const next: Item[] = titles.map((title) => ({
      id: uid(),
      durationSeconds: seconds,
      operatorNote: draft.notes.trim(),
      ...(song ? { sungLanguage: multiple ? guess(title, data.planProtocol) : language } : {}),
      ...(reading && !multiple && draft.liturgyText?.trim() ? { liturgyText: draft.liturgyText.trim() } : {}),
      ...(talk && draft.speaker?.trim() ? { speaker: draft.speaker.trim() } : {}),
      ...(talk && draft.topic?.trim() ? { topic: draft.topic.trim() } : {}),
      ...(source
        ? { presentation: { name: source.name, presentationId: source.id, groupOrder: draft.groupOrder } }
        : laptop
          ? { laptop: title }
          : { placeholder: title }),
      ...(data.planCategories && !laptop
        ? { libraryCategory: category.id, planningTitle: source && source.name !== title ? title : "" }
        : {}),
    }));
    edit(insertCards(doc, next, section.id, anchor), next[0].id);
    done();
    if (Array.isArray(files)) return receive(next[0].id, files, useFor);
    choose(next[0].id, files ? "materials" : "details");
    if (files) {
      const destination = { doc: doc.id, item: next[0].id, tab, useFor };
      void uploads.importFile(destination, files, flush);
    }
  }
  if (source === "link")
    return (
      <ImportLink
        category={category?.id}
        creating
        select={link}
        close={() => {
          browse(undefined);
          focusAction("import-source", true);
        }}
        attach={(file) => attach("source" in file ? file : [file])}
      />
    );
  if (source === "song")
    return <Lyrics newFor={doc.id} initialTitle={draft.title} added={link} close={() => browse(undefined)} />;
  if (source === "passage")
    return <BibleSearch initial={draft.reference} onSelect={link} close={() => browse(undefined)} />;
  if (source === "library" && category)
    return (
      <LibraryPicker
        category={category.id}
        selected={draft.linked?.id}
        onPick={(...args) => leavePanel(() => link(...args))}
        create={!draft.linked ? () => leavePanel(() => browse("song")) : undefined}
        emptyAction={
          deck &&
          !draft.linked && (
            <Button
              label={t("Upload from this device")}
              icon={UploadSimple}
              onPress={() => void fromDevice()}
            />
          )
        }
        close={() => {
          browse(undefined);
          focusAction("booth-library", true);
        }}
      />
    );
  return (
    <Sheet
      title={t("Add card")}
      status={
        section && (
          <Text variant="small" muted>
            {section.name}
          </Text>
        )
      }
      onDismiss={done}
      locked={picking}
      footer={
        category &&
        !choosing && (
          <Button
            label={
              multiple
                ? t("Add {{count}} cards", { count: titles.length })
                : t(
                    useFor
                      ? "Add card and use file"
                      : Array.isArray(files)
                        ? "Add card and upload"
                        : files
                          ? "Add card and import"
                          : !draft.linked &&
                              !laptop &&
                              (deck || media || category.id === "Song" || category.id === "Ayat")
                            ? "Add title only"
                            : "Add card",
                  )
            }
            testID="insert"
            tone="primary"
            disabled={
              picking || !editable || !!invalid || !titles.length || !section || Number.isNaN(seconds)
            }
            onPress={submit}
          />
        )
      }
      onBack={
        choosing
          ? () => {
              travel.depart(draft.category, true);
              select(false);
            }
          : undefined
      }
      dismissLabel={choosing ? t("Back") : undefined}
    >
      <CheckpointNotice copy={copy} failed={checkpoint.failed} />
      {!category || choosing ? (
        <Categories selected={draft.category} onSelect={pick} travel={travel} />
      ) : (
        <>
          <View style={styles.between} testID="card-type">
            <View style={styles.fill}>
              <SharedTitle id={category.id} travel={travel} editor>
                <Text variant="label">{t(category.label)}</Text>
              </SharedTitle>
            </View>
            <Button
              label={t("Change")}
              icon={width < 245 * scale ? PencilSimple : undefined}
              onlyIcon={width < 245 * scale}
              small
              tone="quiet"
              onPress={() => {
                travel.depart(category.id, false);
                select(true);
              }}
              disabled={picking || !!draft.liturgyText?.trim()}
            />
          </View>
          {!multiple && category.id === "Ayat" && canSearchBible(data) && (
            <DetailAction
              icon={BookOpen}
              testID="choose-passage"
              label={t("Choose passage")}
              disabled={!reachable}
              action={() => leavePanel(() => browse("passage"))}
            />
          )}
          {!multiple && (
            <Reveal
              key={first || laptop ? "selected" : "sources"}
              style={{ gap: 2 }}
              delay={first ? 0 : 115}
              distance={14}
              duration={245}
            >
              {first ? (
                <View style={styles.row}>
                  {chosenFormat ? <FormatMark kind={chosenFormat} /> : <File size={22} />}
                  <View style={styles.fill}>
                    <Text variant="label" accessibilityLabel={first.name}>
                      {transferName(
                        first.name,
                        Math.max(20, Math.floor((Math.min(width, 496) - 136) / scale / 4)),
                      )}
                    </Text>
                    {Array.isArray(files) && (
                      <Text muted variant="small">
                        {files.length > 1
                          ? t("{{count}} images in filename order", { count: files.length })
                          : size(files[0].bytes)}
                      </Text>
                    )}
                  </View>
                  <Button
                    label={t("Remove selection")}
                    testID="remove-source"
                    onlyIcon
                    icon={XCircle}
                    tone="quiet"
                    onPress={() => {
                      setFiles(undefined);
                      update({ title: customTitle });
                      focusAction("card-source", true);
                    }}
                  />
                </View>
              ) : laptop ? (
                <View style={styles.row}>
                  <Laptop size={22} />
                  <View style={styles.fill}>
                    <Text variant="label">{t("Screen from the speaker's laptop")}</Text>
                    <Text muted variant="small">
                      {t("At the church, the operator gives the speaker a code to connect the laptop.")}
                    </Text>
                  </View>
                  <Button
                    label={t("Remove selection")}
                    testID="remove-source"
                    onlyIcon
                    icon={XCircle}
                    tone="quiet"
                    onPress={() => {
                      update({
                        laptop: undefined,
                        title: draft.title === t("Speaker's laptop") ? "" : draft.title,
                      });
                      focusAction("card-laptop", true);
                    }}
                  />
                </View>
              ) : (
                <>
                  {(deck || media) && !draft.linked && (
                    <>
                      <View style={{ borderRadius: 12, borderWidth: 1, borderColor: color.edge }}>
                        <DetailAction
                          testID="card-source"
                          hint={t(
                            media ? "JPG, PNG, WebP or MP4" : pptx ? "PDF, PPTX or images" : "PDF or images",
                          )}
                          label={t("Upload from this device")}
                          leading={<UploadSimple color={color.brand} size={22} weight="bold" />}
                          disabled={picking || !editable}
                          action={() => void fromDevice()}
                        />
                      </View>
                      {!!error && <Notice tone="fault">{error}</Notice>}
                      <LinkButton
                        category={category.id}
                        allowDeck
                        disabled={picking}
                        choose={() => leavePanel(() => browse("link"))}
                      />
                    </>
                  )}
                  {hasLibraryItems(category.id) && (
                    <DetailAction
                      testID="booth-library"
                      label={t(draft.linked ? "Change booth library item" : "Choose from booth library")}
                      hint={draft.linked?.name}
                      icon={Books}
                      disabled={picking}
                      action={() => leavePanel(() => browse("library"))}
                    />
                  )}
                  {deck && !draft.linked && laptopCards(data) && (
                    <DetailAction
                      testID="card-laptop"
                      label={t("Screen from the speaker's laptop")}
                      hint={t("The speaker uses their own laptop")}
                      icon={Laptop}
                      disabled={picking || !editable}
                      action={() => {
                        update({ laptop: true, title: draft.title || t("Speaker's laptop") });
                        focusAction("remove-source", true);
                      }}
                    />
                  )}
                  {category.id === "Song" && !draft.linked && (
                    <LyricAction
                      newFor={doc.id}
                      title={draft.title}
                      open={() => leavePanel(() => browse("song"))}
                    />
                  )}
                  {song && (
                    <SungLanguage
                      testID="new-sung-language"
                      value={language}
                      change={(sungLanguage) => update({ sungLanguage })}
                    />
                  )}
                </>
              )}
            </Reveal>
          )}
          <Field
            label={t(multiple ? "Card titles" : "Card title")}
            value={draft.list ?? draft.title}
            multiline={!draft.linked && !files && !laptop}
            wrapValue={!!draft.linked || !!files || laptop}
            testID="new-card-title"
            style={{ minHeight: multiple ? 120 : 48 }}
            maxLength={draft.linked || files || laptop ? 160 : 20000}
            placeholder={t(
              reading || draft.linked || files || laptop
                ? "Title in the rundown"
                : "Type a title or paste a list",
            )}
            helper={multiple ? t("Enter one title per line") : undefined}
            onChangeText={(value) => {
              if (reading && value.trim().includes("\n") && !draft.liturgyText) {
                update({ liturgyText: value });
                return;
              }
              update({ title: value.split("\n")[0], list: value.includes("\n") ? value : undefined });
            }}
          />
          {!!invalid && <Notice tone="fault">{invalid}</Notice>}
          {talk && (
            <>
              <Field
                label={t("Speaker name")}
                value={draft.speaker ?? ""}
                testID="new-speaker"
                maxLength={160}
                onChangeText={(speaker) => update({ speaker })}
              />
              <Field
                label={t("Talk title or topic")}
                value={draft.topic ?? ""}
                testID="new-topic"
                maxLength={160}
                onChangeText={(topic) => update({ topic })}
              />
            </>
          )}
          {reading && !multiple && (
            <Field
              label={t("Reading text")}
              value={draft.liturgyText ?? ""}
              multiline
              maxLength={20000}
              onChangeText={(liturgyText) => update({ liturgyText })}
            />
          )}
          <Row
            label={t("Duration and operator note")}
            accessibilityState={{ expanded: details }}
            onPress={() => expand(!details)}
          >
            <Text variant="label" style={styles.fill}>
              {t("Duration and operator note")}
            </Text>
            <Disclosure open={details} />
          </Row>
          {!details && Number.isNaN(seconds) && <Notice tone="fault">{durationError()}</Notice>}
          {details && (
            <Reveal style={styles.stack}>
              <MinuteField
                beside
                label={t(multiple ? "Duration per card" : "Duration")}
                value={draft.duration}
                error={Number.isNaN(seconds) ? durationError() : undefined}
                onChangeText={(duration) => update({ duration })}
              />
              <Field
                label={t("Operator note")}
                value={draft.notes}
                onChangeText={(notes) => update({ notes })}
                maxLength={4000}
                multiline
                style={{ minHeight: 76 }}
              />
            </Reveal>
          )}
        </>
      )}
    </Sheet>
  );
}
