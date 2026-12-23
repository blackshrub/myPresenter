import { useState } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, Switch, styles, Text } from "@/components/controls";
import { ArrowDown, ArrowUp, FileVideo, Image, Plus, Trash, X } from "@/components/icons";
import { Drag, ReorderRow, useReorder } from "@/components/reorder";
import { Sheet } from "@/components/sheet";
import { DownloadOriginal } from "@/features/library/original";
import { usePlan } from "@/features/rundowns/edit";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import { rowKeys } from "@/platform/keyboard";
import type { MaterialAsset } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { Thumbnail, useVisibleSlides } from "./thumbnail";
import { useMaterials } from "./use-materials";

export function Materials() {
  const { show, active, materialFiles } = usePlan();
  const t = useT();
  const {
    view,
    tiles,
    current,
    choose,
    chosen,
    place,
    choices,
    guest,
    unresolved,
    perform,
    disabled,
    busy,
    blocked,
    error,
    status,
    move,
    insert,
  } = useMaterials();
  const [search, find] = useState("");
  const [library, expand] = useState(false);
  const title =
    materialFiles.length && !view
      ? t("Prepare files")
      : !active?.sequenceId && active?.libraryCategory === "Media"
        ? t("Posters and videos")
        : t("Slides and videos");
  const assets = view?.assets ?? [];
  const list = assets.filter((a) => a.name.toLocaleLowerCase().includes(search.trim().toLocaleLowerCase()));
  const request = assets.find((a) => a.after != null);
  const suggested = chosen ?? request;
  const after = suggested?.after
    ? tiles.findIndex((tile) => "page" in tile && tile.enabled && tile.page === suggested.after)
    : -1;
  const picked = tiles[current];
  // A clip changes positions without remounting the surrounding slide rows.
  const ids = tiles.map((tile) => ("clip" in tile ? `clip:${tile.clip}` : String(tile.index)));
  const drag = useReorder((id, target) => {
    if (disabled) return;
    const at = ids.indexOf(target.id);
    if (at < 0) return;
    const to = at + Number(target.after);
    if (id.startsWith("asset:")) {
      const asset = assets.find((a) => a.key === id.slice(6));
      if (asset) insert(asset, to);
    } else {
      const from = ids.indexOf(id);
      if (from >= 0) move(from, to - Number(from < to));
    }
  });
  const previews = useVisibleSlides(drag.row, tiles, !!unresolved);
  const selectAsset = (asset: MaterialAsset) => {
    if (!view?.deck) {
      void perform({ action: "assign", key: asset.key });
      return;
    }
    place(asset);
    expand(false);
    focusAction("selected-material", true);
  };
  const phase =
    busy === "view"
      ? t("Loading from the booth…")
      : busy === "attach"
        ? t("Preparing the files in the booth library…")
        : busy === "insert"
          ? t("Adding video…")
          : t("Saving…");
  return (
    <Sheet
      title={title}
      scrollProps={previews.scroll}
      wide
      locked={!!busy && busy !== "view"}
      onDismiss={() => show("")}
    >
      {!!view?.title && <Text variant="subheading">{view.title}</Text>}
      {!!(busy || status) && (
        <Text variant="small" muted accessibilityLiveRegion="polite">
          {busy ? phase : status}
        </Text>
      )}
      {!!error && <Notice tone="fault">{error}</Notice>}
      {!!blocked && !busy && (
        <Notice tone="wait">{t("Check the connection and reopen this card for the latest order.")}</Notice>
      )}
      {!!unresolved && (
        <Text variant="subheading">{t("Play {{video}} after which slide?", { video: unresolved.name })}</Text>
      )}
      {view && !unresolved && (library || (!view.deck && !!view.assets)) && (
        <View style={styles.tight}>
          {assets.length > 5 && (
            <Field
              label={t(view.deck ? "Search videos" : "Search library")}
              value={search}
              onChangeText={find}
            />
          )}
          {list.map((asset) => {
            const Glyph = asset.video ? FileVideo : Image;
            return (
              <View key={asset.key} style={styles.row}>
                {view.deck && !disabled && <Drag drag={drag} id={`asset:${asset.key}`} />}
                <Row
                  label={asset.name}
                  style={{ flex: 1 }}
                  onPress={() => selectAsset(asset)}
                  disabled={disabled}
                >
                  <Glyph size={22} />
                  <View style={styles.fill}>
                    <Text variant="label">{asset.name}</Text>
                    {asset.after ? (
                      <Text variant="small" muted>
                        {t("Requested after slide {{n}}", { n: asset.after })}
                      </Text>
                    ) : asset.attached ? (
                      <Text variant="small" muted>
                        {t("On this card")}
                      </Text>
                    ) : null}
                  </View>
                  <Plus size={18} />
                </Row>
                {asset.original && <DownloadOriginal file={asset.original} />}
              </View>
            );
          })}
          {!list.length && (
            <Text muted>
              {t(
                search
                  ? "No matches. Try a different search."
                  : view.deck
                    ? "Attach an MP4 in Files. It appears here when the booth receives it."
                    : "No posters or videos in the booth library.",
              )}
            </Text>
          )}
        </View>
      )}
      {view?.deck && !unresolved && (
        <>
          {!!suggested && after >= 0 && (
            <Button
              label={t("Insert {{name}} after slide {{n}}", {
                name: suggested.name,
                n: suggested.after ?? 0,
              })}
              tone="primary"
              icon={FileVideo}
              onPress={() => insert(suggested, after + 1)}
              disabled={disabled}
            />
          )}
          {chosen ? (
            <View style={styles.row}>
              <Text>{t("Select the slide before {{name}}.", { name: chosen.name })}</Text>
              <Button label={t("Cancel insertion")} icon={X} onlyIcon onPress={() => place(undefined)} />
            </View>
          ) : (
            <View style={styles.wrap}>
              <Button
                label={t(library ? "Hide videos" : "Add video")}
                small
                icon={library ? X : Plus}
                onPress={() => expand(!library)}
                disabled={disabled}
              />
              {request && after < 0 && !library && (
                <Button
                  small
                  label={t("Place {{name}}", { name: request.name })}
                  onPress={() => selectAsset(request)}
                  disabled={disabled}
                />
              )}
            </View>
          )}
        </>
      )}
      {view && !!tiles.length && (
        <>
          {!unresolved && (
            <Text variant="small" muted>
              {t("Drag to change the order or select a row and use the arrows.")}
            </Text>
          )}
          <View style={{ gap: 4 }} ref={previews.list} collapsable={false}>
            {tiles.map((tile, i) => {
              const clip = "clip" in tile;
              const selected = i === current;
              if (unresolved && (clip || !tile.enabled)) return null;
              const match = !clip && unresolved?.candidates?.includes(tile.page);
              const name = clip ? tile.name : t("Slide {{page}}", { page: tile.page });
              const label =
                unresolved && !clip
                  ? t("After slide {{page}}", { page: tile.page })
                  : chosen
                    ? t("Insert video after {{name}}", { name })
                    : name;
              function activate() {
                if (unresolved && !clip)
                  void perform(
                    { action: "revision", choices: { ...choices, [unresolved.id]: tile.page } },
                    i,
                  );
                else if (chosen) insert(chosen, i + 1);
                else choose(i);
              }
              return (
                <ReorderRow drag={drag} id={ids[i]} key={ids[i]} style={styles.wrap}>
                  <View style={[styles.row, styles.shrink, { flexGrow: 1, flexBasis: 340 }]}>
                    {!unresolved &&
                      !chosen &&
                      (disabled ? <View style={{ width: 44 }} /> : <Drag id={ids[i]} drag={drag} />)}
                    <Row
                      {...(!unresolved && !chosen && !disabled && rowKeys((by) => move(i, i + by)))}
                      label={
                        match
                          ? `${label}, ${t("Matches previous slide")}`
                          : unresolved
                            ? label
                            : t("{{name}}, position {{n}}", { name: label, n: i + 1 })
                      }
                      testID={
                        match
                          ? "matching-tile"
                          : unresolved
                            ? "material-tile"
                            : selected
                              ? "selected-material"
                              : undefined
                      }
                      disabled={disabled}
                      style={{ flex: 1, ...(match && { borderColor: color.ink, borderWidth: 1 }) }}
                      selected={!unresolved && selected && !chosen}
                      onPress={activate}
                    >
                      {clip ? (
                        <FileVideo size={26} />
                      ) : (
                        <Thumbnail
                          tile={tile}
                          view={view}
                          guest={guest}
                          visible={previews.visible.has(tile.index)}
                        />
                      )}
                      <View style={styles.fill}>
                        <Text variant="label">{label}</Text>
                        {!unresolved && !chosen && (clip || tile.page !== i + 1) && (
                          <Text muted variant="small">
                            {t("Position {{n}}", { n: i + 1 })}
                          </Text>
                        )}
                        {match && (
                          <Text variant="small" muted>
                            {t("Matches previous slide")}
                          </Text>
                        )}
                        {!clip && !tile.enabled && (
                          <Text muted variant="small">
                            {t("Hidden")}
                          </Text>
                        )}
                      </View>
                    </Row>
                  </View>
                  {selected && !chosen && !unresolved && picked && (
                    <View
                      style={[styles.wrap, styles.shrink, { justifyContent: "flex-end", marginLeft: "auto" }]}
                    >
                      {"clip" in picked && (
                        <View style={[styles.row, styles.shrink]}>
                          <Text variant="small">{t("Continue after video")}</Text>
                          <Switch
                            accessibilityLabel={t("Continue after video")}
                            value={picked.advance}
                            disabled={disabled}
                            onValueChange={(advance) =>
                              void perform({ action: "advance", from: current, advance })
                            }
                          />
                        </View>
                      )}
                      <View style={styles.row}>
                        {"clip" in picked && (
                          <Button
                            label={t("Remove video")}
                            onlyIcon
                            tone="quiet"
                            small
                            icon={Trash}
                            onPress={() => void perform({ action: "remove", from: current }, current, true)}
                            disabled={disabled}
                          />
                        )}
                        <Button
                          label={t("Move earlier")}
                          icon={ArrowUp}
                          small
                          onlyIcon
                          disabled={disabled || current === 0}
                          onPress={() => move(current, current - 1)}
                        />
                        <Button
                          label={t("Move later")}
                          icon={ArrowDown}
                          small
                          onlyIcon
                          disabled={disabled || current === tiles.length - 1}
                          onPress={() => move(current, current + 1)}
                        />
                      </View>
                    </View>
                  )}
                </ReorderRow>
              );
            })}
          </View>
        </>
      )}
      {view && !view.deck && !view.assets && !busy && <Button label={t("Done")} onPress={() => show("")} />}
    </Sheet>
  );
}
