import { useRouter } from "expo-router";
import { type ReactNode, useEffect, useEffectEvent, useState } from "react";
import { View } from "react-native";
import { Button, Field, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import {
  CalendarBlank,
  CaretLeft,
  Copy,
  DotsThreeCircle,
  Flag,
  MagnifyingGlass,
  Play,
  Plus,
  Printer,
  Stack,
  XCircle,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, SheetRoute } from "@/components/sheet";
import { TransferStrip } from "@/features/attachments/activity";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import { useDocumentKeys } from "@/platform/keyboard";
import type { PlanDoc } from "@/services/api/routes";
import { useHold } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { Materials } from "../attachments/materials";
import { SaveAs } from "../attachments/save-as";
import { ReportConcern } from "../auth/concerns";
import { BoothButton } from "../booths/workspace";
import { CardLyrics } from "../library/lyrics";
import { LinkPassage } from "../library/passage";
import { Assign } from "../library/picker";
import { CardPreview } from "../library/preview";
import { useChecks } from "../readiness/checks";
import { ReadinessButton, useOpenCardStep } from "../readiness/panel";
import { SpeakerLink } from "../speakers/speaker-link";
import { copyForm, NewDocument } from "../templates/create-document";
import { AddCard, Category } from "./card-form";
import { CategoryMark, cardAppearance } from "./category-mark";
import { DeleteAction, DeleteRequested, DeleteRundown } from "./delete-rundown";
import { DocumentDetails, InsertionInstruction, Move, Remove, SegmentDialog } from "./document-forms";
import { SharedTitle, type Transition } from "./document-title";
import { EditContext, useEdit, usePlan } from "./edit";
import { QuickHelp } from "./help";
import { CardActions, Inspector } from "./inspector";
import {
  attachmentsFor,
  cardTime,
  clock,
  dateLabel,
  details,
  itemLabels,
  itemType,
  type Tab,
  titleOf,
} from "./model";
import { PrintPanel } from "./print-panel";
import { type FormCopy, Recovery } from "./recovery";
import { Review, SaveStatus } from "./save-status";
import { ServicePreview } from "./service-preview";
import { Timeline } from "./timeline";

function Find() {
  const t = useT();
  const { doc, cards, data, choose, selected } = usePlan();
  const { height, scale, editorWidth } = useLayout();
  const [query, search] = useState("");
  const term = query.trim().toLocaleLowerCase();
  const timing = details(doc);
  const groups = doc.segments.flatMap((segment) => {
    const rows = (segment.items ?? []).map((card) => {
      const title = titleOf(card, data.presentations);
      const { type, logo } = cardAppearance(card, data, attachmentsFor(data, doc, card));
      const category = t(itemLabels[type]);
      const note = card.operatorNote?.split(/\r?\n/).find((line) => line.toLocaleLowerCase().includes(term));
      const slot = timing.rows.get(card.id);
      const time = cardTime(slot);
      return { card, title, category, time, note, type, logo };
    });
    const direct = term
      ? rows.filter(({ title, category, card, note }) =>
          [title, category, card.libraryCategory, card.liturgyText, note].some((text) =>
            text?.toLocaleLowerCase().includes(term),
          ),
        )
      : rows;
    const matches = !direct.length && segment.name.toLocaleLowerCase().includes(term) ? rows : direct;
    return matches.length ? [{ segment, matches }] : [];
  });
  const label = t("Title, note or segment");
  const compact = editorWidth < 300 * scale;
  return (
    <>
      <Field
        testID="find-card-query"
        label={label}
        hiddenLabel={!compact}
        placeholder={compact ? undefined : label}
        value={query}
        autoComplete="off"
        onChangeText={search}
        autoCorrect={false}
        autoCapitalize="none"
        returnKeyType="search"
        trailing={
          query ? (
            <Button
              label={t("Clear search")}
              onlyIcon
              tone="quiet"
              icon={XCircle}
              onPress={() => {
                search("");
                focusAction("find-card-query", true);
              }}
            />
          ) : null
        }
      />
      <View
        style={[
          styles.stack,
          { minHeight: Math.min(height * 0.47, (cards.length * 46 + doc.segments.length * 34) * scale) },
        ]}
      >
        {groups.map(({ segment, matches }) => (
          <View key={segment.id}>
            <Text
              variant="caption"
              muted
              accessibilityRole="header"
              style={{ marginHorizontal: 8, marginBottom: 4 }}
            >
              {segment.name}
            </Text>
            {matches.map(({ card, title, category, time, note, type, logo }) => (
              <Row
                key={card.id}
                label={title}
                accessibilityHint={[category, segment.name, time, note].filter(Boolean).join(", ")}
                selected={card.id === selected}
                onPress={() => choose(card.id)}
              >
                <CategoryMark kind={type} format={logo} />
                <View style={styles.fill}>
                  <Text variant="label">{title}</Text>
                  {!!note && (
                    <Text variant="small" muted numberOfLines={2}>
                      {note}
                    </Text>
                  )}
                  {!!time && compact && (
                    <Text variant="small" muted>
                      {time}
                    </Text>
                  )}
                </View>
                {!!time && !compact && (
                  <Text variant="small" muted style={{ fontVariant: ["tabular-nums"], flexShrink: 0 }}>
                    {time}
                  </Text>
                )}
              </Row>
            ))}
          </View>
        ))}
        {!groups.length && <Text muted>{t("No matches. Try a different search.")}</Text>}
      </View>
    </>
  );
}

function useHeaderSearch() {
  const { editorWidth, scale } = useLayout();
  return editorWidth >= 340 * scale;
}
function Menu({ page }: { page: "more" | "search" | "print" }) {
  const { doc, tab, cards, show, job, pending, reachable, leavePanel } = usePlan();
  const { rail, width, scale } = useLayout();
  const headerSearch = useHeaderSearch();
  const inlineHelp = width >= 370 * scale;
  const schedule = [dateLabel(doc.date), doc.startMinute != null ? clock(doc.startMinute) : ""]
    .filter(Boolean)
    .join(" · ");
  const t = useT();
  return (
    <Sheet
      title={page === "more" ? doc.name : t(page === "search" ? "Find card" : "Print and export")}
      context={page === "more" ? t("More actions") : undefined}
      wide={page === "print"}
      step={page}
      onDismiss={() => show("")}
      status={
        page === "more" && tab === "rundowns" && schedule ? (
          <Text variant="small" muted>
            {schedule}
          </Text>
        ) : undefined
      }
    >
      {page === "print" ? (
        <PrintPanel />
      ) : page === "search" ? (
        <Find />
      ) : (
        <>
          <View style={{ gap: 2 }}>
            <DetailAction
              icon={tab === "templates" ? Stack : CalendarBlank}
              label={t(tab === "templates" ? "Template details" : "Service details")}
              action={() => show("details")}
            />
            {!headerSearch && cards.length > 0 && (
              <DetailAction icon={MagnifyingGlass} label={t("Find card")} action={() => show("search")} />
            )}
            {tab === "rundowns" && cards.length > 0 && (
              <DetailAction icon={Play} label={t("Preview service")} action={() => show("service-preview")} />
            )}
            <DetailAction icon={Printer} label={t("Print and export")} action={() => show("print")} />
          </View>
          <View style={styles.line} />
          <View style={{ gap: 2 }}>
            <DetailAction
              icon={tab === "templates" ? Plus : Stack}
              label={t(tab === "templates" ? "Use template" : "Save as template")}
              hint={tab === "templates" ? t("Add rundown") : undefined}
              action={() => show("template-copy")}
              disabled={!!job || !!pending || !reachable}
            />
            <DetailAction
              icon={Copy}
              label={t("Make a copy")}
              action={() => show("copy")}
              disabled={!!job || !!pending || !reachable}
            />
            {(!reachable || !!job || !!pending) && (
              <Text variant="small" muted style={{ paddingHorizontal: 10 }}>
                {t(
                  !reachable
                    ? "Connect to the internet to make a copy."
                    : "Wait for the booth to save the original before copying.",
                )}
              </Text>
            )}
          </View>
          <DeleteAction />
          <View style={styles.line} />
          {inlineHelp ? (
            <View style={styles.wrap}>
              <QuickHelp inline />
              <Button
                small
                tone="quiet"
                icon={Flag}
                label={t("Report a concern")}
                onPress={() => show("report")}
              />
            </View>
          ) : (
            <View style={{ gap: 2 }}>
              <QuickHelp />
              <DetailAction icon={Flag} label={t("Report a concern")} action={() => show("report")} />
            </View>
          )}
          {!rail && (
            <>
              <View style={styles.line} />
              <BoothButton
                onOpen={(open) =>
                  leavePanel(() => {
                    show("");
                    open();
                  })
                }
              />
            </>
          )}
        </>
      )}
    </Sheet>
  );
}
function Header({
  travel,
  title,
  overflow,
  checks,
}: {
  travel: Transition;
  title: boolean;
  overflow: () => void;
  checks: ReturnType<typeof useChecks>;
}) {
  const t = useT();
  const { doc, tab, back, show, booth, data, cards } = usePlan();
  const headerSearch = useHeaderSearch();
  const { editorWidth, scale } = useLayout();
  const compact = editorWidth < 620 * scale;
  const narrow = editorWidth < 205 * scale;
  return (
    <View testID="editor-header" style={{ zIndex: 2, borderBottomWidth: 1, borderColor: color.line }}>
      <View
        style={[
          styles.row,
          {
            gap: compact ? 0 : 4,
            justifyContent: "space-between",
            paddingLeft: compact ? 4 : 12,
            paddingRight: compact ? 12 : 20,
            paddingVertical: compact ? 4 : 12,
          },
        ]}
      >
        <Button
          label={t(tab === "templates" ? "Back to templates" : "Back to rundowns")}
          icon={CaretLeft}
          onlyIcon
          tone="quiet"
          testID="return-focus"
          onPress={back}
        />
        {!narrow && (
          <View style={[styles.fill, { paddingRight: 4 }]}>
            {title ? (
              <SharedTitle id={doc.id} travel={travel} editor>
                <Text
                  accessibilityRole="header"
                  variant={compact ? "subheading" : "heading"}
                  onLayout={(event) => {
                    if (event.nativeEvent.layout.height > (compact ? 29 : 35) * scale) overflow();
                  }}
                  accessibilityLabel={doc.name}
                >
                  {doc.name}
                </Text>
              </SharedTitle>
            ) : (
              <Text variant={compact ? "item" : "heading"} accessibilityRole="header">
                {t(tab === "templates" ? "Template" : "Rundown")}
              </Text>
            )}
            <Reveal delay={travel.origin?.editor ? 92 : 0} distance={2}>
              <SaveStatus mode="inline" brief={editorWidth < 440 * scale} />
            </Reveal>
          </View>
        )}
        {headerSearch && cards.length > 0 && (
          <Button
            label={t("Find card")}
            onlyIcon
            icon={MagnifyingGlass}
            tone="quiet"
            onPress={() => show("search")}
          />
        )}
        <ReadinessButton checks={checks} />
        <Row
          label={t("More actions")}
          accessibilityHint={t(tab === "templates" ? "Template details" : "Service details")}
          style={{
            minWidth: 44,
            minHeight: 44,
            paddingHorizontal: 7,
            paddingVertical: 7,
            justifyContent: "center",
          }}
          onPress={() => show("more")}
        >
          <DotsThreeCircle size={28} color={color.ink} weight="bold" />
        </Row>
      </View>
      <SaveStatus mode="alert" />
      <TransferStrip booth={booth.id} files={data.attachments} />
    </View>
  );
}
function Dialogs({
  copy,
  dismiss,
  checks,
}: {
  copy?: FormCopy;
  dismiss: () => void;
  checks: ReturnType<typeof useChecks>;
}) {
  const { doc, tab, panel, show, data, active } = usePlan();
  const router = useRouter();
  if (typeof panel === "object") return <SaveAs review={panel} />;
  switch (panel) {
    case "report":
      return <ReportConcern documentName={doc.name} dismiss={() => show("")} />;
    case "print":
    case "search":
    case "more":
      return <Menu page={panel} />;
    case "card-actions":
      return <CardActions />;
    case "move":
      return <Move />;
    case "remove":
      return <Remove />;
    case "delete":
      return <DeleteRundown />;
    case "placement":
      return <InsertionInstruction />;
    case "category":
      return <Category />;
    case "section":
      return <SegmentDialog copy={copy} dismiss={dismiss} />;
    case "add":
      return <AddCard copy={copy} dismiss={dismiss} />;
    case "details":
      return <DocumentDetails copy={copy} dismiss={dismiss} />;
    case "assign":
      return <Assign />;
    case "sequence":
      return <Materials />;
    case "lyrics":
      return <CardLyrics />;
    case "speaker":
      return <SpeakerLink />;
    case "order":
      return <CardLyrics start="order" />;
    case "service-preview":
      return <ServicePreview readiness={checks.result} />;
    case "preview":
      return active && itemType(active, data.presentations) === "song" ? (
        <CardLyrics start="preview" />
      ) : (
        <CardPreview />
      );
    case "passage":
      return <LinkPassage />;
    case "compare":
      return <Review />;
    case "template-copy":
    case "copy": {
      const destination = panel === "copy" ? tab : tab === "templates" ? "rundowns" : "templates";
      return (
        <NewDocument
          tab={destination}
          onDismiss={() => show("")}
          initial={copyForm(doc, tab, destination, data.epoch)}
          open={(id) => {
            show("");
            if (destination === tab) router.setParams({ doc: id });
            else
              router.navigate({
                pathname: destination === "rundowns" ? "/rundowns" : "/templates",
                params: { doc: id },
              });
          }}
        />
      );
    }
    default:
      return null;
  }
}
// Recheck the selected finding against the current revision after navigation.
// A changed card must not open an obsolete picker or a different suggestion.
function OpenFinding({ item, checks }: { item: string; checks: ReturnType<typeof useChecks> }) {
  const open = useOpenCardStep();
  const { show } = usePlan();
  const enter = useEffectEvent((id: string) => {
    const step = checks.result.byCard.get(id);
    if (step && !step.file && step.action !== "wait") open(step);
    else show("readiness");
  });
  useEffect(() => {
    enter(item);
  }, [item]);
  return null;
}

export function Editor({
  initialReadiness,
  travel,
  tab,
  confirmed,
  back,
  initial,
  clear,
  recover,
}: {
  tab: Tab;
  initialReadiness?: { item?: string };
  confirmed: PlanDoc;
  travel: Transition;
  back: () => void;
  initial?: FormCopy;
  clear: () => void;
  recover: () => void;
}) {
  const state = useEdit(tab, confirmed, back, initialReadiness && !initialReadiness.item ? "readiness" : "");
  const checks = useChecks(state);
  useHold(!!state.job || state.live);
  const { editorWidth, scale } = useLayout();
  // If the title wraps, it belongs with the date in the scrolling rundown.
  const fit = JSON.stringify([state.doc.name, editorWidth, scale]);
  const [wrapped, setWrapped] = useState("");
  const inTimeline =
    editorWidth < 205 * scale ||
    fit === wrapped ||
    state.doc.name.includes("\n") ||
    state.doc.name.length > Math.max(10, (editorWidth / scale - 168) / 8);
  const heading: ReactNode = inTimeline && (
    <View style={{ paddingTop: 6, paddingHorizontal: 8, paddingBottom: 6 }}>
      <SharedTitle id={state.doc.id} travel={travel} editor>
        <Text
          variant={state.doc.name.length > 34 || editorWidth < 205 * scale ? "subheading" : "heading"}
          accessibilityRole="header"
        >
          {state.doc.name}
        </Text>
      </SharedTitle>
      {editorWidth < 205 * scale && <SaveStatus mode="inline" brief />}
    </View>
  );
  useDocumentKeys({
    save: state.panel || !state.editable ? undefined : () => void state.flush(),
    print: state.panel ? undefined : () => state.show("print"),
    close:
      state.split && state.active && !state.panel
        ? () => {
            const source = state.selectedRow.current;
            state.close();
            source?.focus();
          }
        : undefined,
  });
  const [copy, setCopy] = useState(initial);
  function resume(copy: FormCopy) {
    const form = copy.value;
    setCopy(copy);
    if (form.form === "section" || form.form === "add") state.resume(form.form, form.segment, form.anchor);
    if (form.form === "details") state.resume("details");
  }
  const startWith = useEffectEvent(resume);
  useEffect(() => {
    if (initial) startWith(initial);
  }, [initial]);
  function dismiss() {
    setCopy(undefined);
    clear();
    state.show("");
  }
  return (
    <EditContext.Provider value={state}>
      {initialReadiness?.item && <OpenFinding item={initialReadiness.item} checks={checks} />}
      <View style={[styles.fill, { flexDirection: "row" }]}>
        <View style={styles.fill}>
          <Header checks={checks} travel={travel} title={!inTimeline} overflow={() => setWrapped(fit)} />
          {/* Keep drag targets stationary as the rundown appears. */}
          <Reveal style={styles.fill} distance={0}>
            <Timeline
              readiness={checks.result}
              recovery={
                <>
                  {heading}
                  <DeleteRequested />
                  {!copy && <Recovery tab={tab} doc={confirmed.id} open={recover} onResume={resume} />}
                </>
              }
            />
          </Reveal>
        </View>
        <Inspector />
      </View>
      <SheetRoute.Provider value={state.panelExit}>
        <Dialogs copy={copy} dismiss={dismiss} checks={checks} />
      </SheetRoute.Provider>
    </EditContext.Provider>
  );
}
