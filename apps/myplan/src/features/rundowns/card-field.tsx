import { useLayoutEffect, useRef, useState } from "react";
import type { TextInput } from "react-native";
import { Field } from "@/components/controls";
import { useT } from "@/i18n";
import type { Item } from "@/services/api/routes";
import { usePlan } from "./edit";
import { MinuteField } from "./minute-field";
import { durationError, locked, minuteValue, parseDuration, titleOf } from "./model";

export type CardProperty = "title" | "duration";

// The inspector and timeline edit the same property. Revert only that
// property on Escape, even when a partial value has already been saved.
export function CardField({
  item,
  field,
  helper,
  finish,
}: {
  item: Item;
  field: CardProperty;
  helper?: string;
  finish?: (restoreFocus: boolean, message?: string) => void;
}) {
  const t = useT();
  const { editable, data, patchItem } = usePlan();
  const timed = field === "duration";
  // A waiting card and a laptop card have no source: their text is the title.
  const key = timed
    ? "durationSeconds"
    : item.placeholder !== undefined
      ? "placeholder"
      : item.laptop !== undefined
        ? "laptop"
        : "planningTitle";
  const writable = editable && !locked(item) && (key !== "planningTitle" || !!data.planCategories);
  const value = timed
    ? minuteValue(item.durationSeconds)
    : (item.placeholder ?? item.laptop ?? (item.planningTitle || titleOf(item, data.presentations)));
  const [input, set] = useState<string>();
  const raw = input ?? value;
  const current = item[key] ?? (timed ? null : "");
  const edit = useRef<{ before: Partial<Item>; last: string | number | null } | null>(null);
  // An ACK can be followed by another editor's change while this field
  // still has focus. Escape must never roll that newer value back.
  useLayoutEffect(() => {
    if (edit.current && edit.current.last !== current) {
      edit.current = null;
      set(undefined);
    }
  }, [current]);
  const closing = useRef(false);
  const control = useRef<React.ComponentRef<typeof TextInput>>(null);
  const quick = !!finish;
  useLayoutEffect(() => {
    // Fabric's initial responder path skips selectTextOnFocus on iOS.
    if (quick) control.current?.focus();
  }, [quick]);
  function error(text: string) {
    if (timed && input !== undefined && Number.isNaN(parseDuration(text))) return durationError();
    if (!timed && !text.trim() && (key === "placeholder" || key === "laptop" || finish))
      return t("Enter a card title.");
  }
  function reset() {
    if (edit.current && edit.current.last === current) patchItem(item, edit.current.before);
    edit.current = null;
  }
  function update(text: string) {
    if (!writable) return;
    set(text);
    if (timed ? Number.isNaN(parseDuration(text)) : error(text)) {
      reset();
      return;
    }
    const last = timed ? parseDuration(text) : text;
    edit.current = { before: edit.current?.before ?? { [key]: current }, last };
    patchItem(item, { [key]: last });
  }
  function end(reason: "submit" | "cancel" | "blur") {
    if (closing.current) return;
    const message = reason === "cancel" ? undefined : error(raw);
    if (message && reason === "submit") return;
    closing.current = true;
    if (reason === "cancel" || message) reset();
    else if (!timed && input !== undefined && input.trim() !== input) update(input.trim());
    edit.current = null;
    set(undefined);
    finish?.(reason !== "blur", message);
  }
  const Input = timed ? MinuteField : Field;
  return (
    <Input
      label={t(timed ? "Duration" : "Card title")}
      inlineEdit={!quick}
      hiddenLabel={!!finish}
      testID={finish ? "edit-in-place" : timed ? "duration" : "card-title"}
      helper={helper}
      value={raw}
      wrapValue={!timed && !finish}
      editable={writable}
      ref={control}
      submitBehavior={quick ? "submit" : undefined}
      selectTextOnFocus={!!finish}
      maxLength={timed ? undefined : 160}
      error={error(raw)}
      onFocus={() => {
        closing.current = false;
      }}
      onChangeText={update}
      onBlur={() => end("blur")}
      returnKeyType="done"
      onSubmitEditing={finish ? () => end("submit") : undefined}
      onKeyPress={(e) => {
        if (!finish || ("isComposing" in e.nativeEvent && e.nativeEvent.isComposing)) return;
        const key = e.nativeEvent.key;
        if (key !== "Escape" && key !== "Enter") return;
        e.preventDefault();
        end(key === "Escape" ? "cancel" : "submit");
      }}
    />
  );
}
