import { useRouter } from "expo-router";
import { useEffect, useState } from "react";
import { AppState, Image, ScrollView, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { Button, Field, Mark, Notice, Row, styles, Text, Waiting } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { ArrowLeft, Check, Key, MagnifyingGlass, SignOut } from "@/components/icons";
import { Landscape } from "@/components/landscape";
import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { Confirm, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { storeToken } from "@/platform/credentials";
import { call, isUnauthorized } from "@/services/api/client";
import type { Access, Member } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { ReportInbox } from "./concerns";
import { LanguageButton } from "./login";

export function Admin() {
  const t = useT();
  const router = useRouter();
  const { compact, scale, width } = useLayout();
  const [name, setName] = useState("");
  const [query, setQuery] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [results, setResults] = useState<Access[]>();
  const [exit, leave] = useSheetExit();
  const [revoke, setRevoke] = useState<Access>();
  const [booths, setBooths] = useState<Member[]>();
  const [selected, setSelected] = useState("");
  const [code, setCode] = useState("");
  const [assignment, setAssignment] = useState<Pick<Access, "name" | "assigned">>();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [searching, setSearching] = useState(false);
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    const controller = new AbortController();
    call("adminIdentity", { signal: controller.signal })
      .then((x) => setName(x.name))
      .catch((e) => {
        if (!isUnauthorized(e) && !controller.signal.aborted) setError(problem(e));
      })
      .finally(() => setLoading(false));
    const subscription = AppState.addEventListener("change", (state) => {
      if (state !== "active") setCode("");
    });
    return () => {
      controller.abort();
      subscription.remove();
    };
  }, []);
  useEffect(() => {
    if (!code) return;
    const timer = setTimeout(() => setCode(""), 60000);
    return () => clearTimeout(timer);
  }, [code]);
  function clear() {
    setName("");
    setPassword("");
    setResults(undefined);
    setRevoke(undefined);
    setQuery("");
    setBooths(undefined);
    setCode("");
    setSelected("");
  }
  async function task(action: () => Promise<void>) {
    if (busy) return;
    setBusy(true);
    setError("");
    setAssignment(undefined);
    try {
      await action();
    } catch (e) {
      if (isUnauthorized(e)) {
        clear();
        await storeToken(undefined, true);
      }
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  }
  function login() {
    void task(async () => {
      const session = await call("adminLogin", { body: { email: email.trim(), password } });
      await storeToken(session.token, true);
      setName(session.name);
      setPassword("");
    });
  }
  function search(term = query) {
    void task(async () => {
      setSearching(true);
      setResults(undefined);
      try {
        setResults(await call("members", { query: { q: term.trim() } }));
      } finally {
        setSearching(false);
      }
    });
  }
  function assign(person: Access) {
    void task(async () => {
      setRevoke(undefined);
      const next = await call(person.assigned ? "revoke" : "grant", { path: { id: person.id } });
      setResults((list) => list?.map((p) => (p.id === person.id ? { ...p, assigned: next.assigned } : p)));
      setAssignment({ name: person.name, assigned: next.assigned });
    });
  }
  function recovery() {
    setCode("");
    setSelected("");
    if (booths) {
      setBooths(undefined);
      return;
    }
    void task(async () => setBooths((await call("recoveryBooths")).booths));
  }
  if (loading) return <Waiting label={t("Checking your session…")} />;
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: color.page }]}>
      <ScrollView
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{
          gap: 24,
          padding: 22,
          alignSelf: "center",
          width: "100%",
          maxWidth: name ? 720 : 480,
        }}
      >
        <View style={styles.between}>
          <Button
            tone="quiet"
            small
            onlyIcon={compact}
            label={t("Back")}
            icon={ArrowLeft}
            onPress={() => router.replace("/")}
          />
          <View style={styles.shrink}>
            <LanguageButton />
          </View>
        </View>
        <Reveal key={name ? "manage" : "signin"} style={styles.tight}>
          {!name && (
            <View style={{ justifyContent: "center", minHeight: width >= 350 * scale ? 100 : 48 }}>
              {width >= 350 * scale && (
                <View
                  pointerEvents="none"
                  style={{
                    position: "absolute",
                    right: 0,
                    width: "62%",
                    height: 100,
                    borderRadius: 15,
                    overflow: "hidden",
                  }}
                >
                  <Landscape fade />
                </View>
              )}
              <Mark />
            </View>
          )}
          <Text accessibilityRole="header" variant="title">
            {name ? t("PIC access") : t("Admin access")}
          </Text>
          <Text muted>
            {name
              ? name === "Superadmin"
                ? name
                : `${name} · Superadmin`
              : t("Use your FaithFlow superadmin account.")}
          </Text>
        </Reveal>
        {error ? <Notice tone="fault">{error}</Notice> : null}
        {!name ? (
          <View style={styles.stack}>
            <Field
              label={t("Email address")}
              value={email}
              onChangeText={setEmail}
              autoCapitalize="none"
              autoComplete="email"
              keyboardType="email-address"
              autoCorrect={false}
            />
            <Field
              label={t("Password")}
              value={password}
              onChangeText={setPassword}
              secureTextEntry
              autoComplete="current-password"
              onSubmitEditing={login}
            />
            <Button
              label={t("Sign in")}
              tone="primary"
              onPress={login}
              busy={busy}
              disabled={!email || !password}
            />
          </View>
        ) : (
          <>
            <View style={[styles.row, { alignItems: "flex-end" }]}>
              <View style={styles.fill}>
                <Field
                  label={t("Find a member")}
                  returnKeyType="search"
                  editable={!busy}
                  value={query}
                  onChangeText={(s) => {
                    setAssignment(undefined);
                    setError("");
                    setQuery(s);
                    setResults(undefined);
                  }}
                  onSubmitEditing={() => {
                    if (query.trim().length >= 2) search();
                  }}
                />
              </View>
              <Button
                onlyIcon={compact}
                style={{ minHeight: 46, minWidth: 46 }}
                icon={MagnifyingGlass}
                label={t("Search")}
                tone="primary"
                busy={searching}
                onPress={() => search()}
                disabled={busy || query.trim().length < 2}
              />
            </View>
            {assignment && (
              <Reveal distance={4}>
                <Notice tone="ok">
                  {t(assignment.assigned ? "Access granted to {{name}}." : "Access revoked for {{name}}.", {
                    name: assignment.name,
                  })}
                </Notice>
              </Reveal>
            )}
            {results?.length === 0 ? <Text muted>{t("No members found.")}</Text> : null}
            {results?.map((person) => (
              <Reveal style={[styles.wrap, { paddingVertical: 6 }]} distance={5} key={person.id}>
                {person.photo && (
                  <Image source={{ uri: person.photo }} style={{ width: 36, height: 36, borderRadius: 18 }} />
                )}
                <View style={{ flex: 1, minWidth: 128 }}>
                  <Text variant="label">{person.name}</Text>
                  <Text muted variant="small">
                    {person.assigned
                      ? t("Access granted")
                      : person.canSignIn
                        ? t("No access")
                        : t("No phone number")}
                  </Text>
                </View>
                <Button
                  small
                  tone={person.assigned ? "quiet" : "primary"}
                  label={person.assigned ? t("Revoke access") : t("Grant access")}
                  disabled={busy || (!person.canSignIn && !person.assigned)}
                  onPress={() => (person.assigned ? setRevoke(person) : assign(person))}
                />
              </Reveal>
            ))}
            <View style={styles.line} />
            <View style={styles.tight}>
              <ReportInbox
                lookup={(term) => {
                  setQuery(term);
                  search(term);
                }}
                expire={() => {
                  clear();
                  void storeToken(undefined, true);
                  setError(t("Your session ended. Sign in again."));
                }}
              />
              <Row
                accessibilityState={{ expanded: !!booths }}
                label={t("Booth recovery code")}
                onPress={recovery}
                disabled={busy}
              >
                <View>
                  <Key size={20} color={color.body} />
                </View>
                <Text variant="label" style={styles.fill}>
                  {t("Booth recovery code")}
                </Text>
                <Disclosure open={!!booths} />
              </Row>
              {booths && (
                <Reveal style={styles.stack}>
                  <Text muted>{t("Confirm the booth ID with the operator before you share the code.")}</Text>
                  {booths.length === 0 && <Text muted>{t("No booth backups available.")}</Text>}
                  {booths.map((b) => (
                    <Row
                      key={b.id}
                      selected={b.id === selected}
                      label={`${b.name} ${b.id}`}
                      disabled={busy}
                      onPress={() => {
                        setCode("");
                        setSelected(b.id);
                      }}
                    >
                      <Text style={styles.fill}>
                        {b.name} · {b.id}
                      </Text>
                      {b.id === selected && <Check size={18} />}
                    </Row>
                  ))}
                  {!!selected && (
                    <Button
                      label={code ? t("Hide code") : t("Show code")}
                      busy={busy}
                      onPress={() =>
                        code
                          ? setCode("")
                          : void task(async () =>
                              setCode((await call("recoveryCode", { path: { id: selected } })).code),
                            )
                      }
                    />
                  )}
                  {!!code && (
                    <Text selectable variant="heading">
                      {code}
                    </Text>
                  )}
                </Reveal>
              )}
              <DetailAction
                direct
                label={t("Sign out")}
                icon={SignOut}
                disabled={busy}
                action={() =>
                  void task(async () => {
                    await call("adminLogout");
                    clear();
                    await storeToken(undefined, true);
                  })
                }
              />
            </View>
            {revoke && (
              <Confirm
                exitRef={exit}
                title={t("Revoke access?")}
                action={t("Revoke access")}
                onCancel={() => setRevoke(undefined)}
                onConfirm={() => leave(() => assign(revoke))}
              >
                {t("myPlan will sign out {{name}}.", { name: revoke.name })}
              </Confirm>
            )}
          </>
        )}
      </ScrollView>
    </SafeAreaView>
  );
}
