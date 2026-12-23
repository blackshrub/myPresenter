import { zodResolver } from "@hookform/resolvers/zod";
import { useRouter } from "expo-router";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { useController, useForm } from "react-hook-form";
import { type TextInput, useWindowDimensions, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { Choices } from "@/components/choices";
import { Button, Field, Mark, Notice, Row, styles, Text } from "@/components/controls";
import { ArrowLeft, ArrowRight, CaretRight, Globe, Lock } from "@/components/icons";
import { Landscape } from "@/components/landscape";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { duration, language, useLocale, useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { FormScroll, keyboardSpace, otpHint } from "@/platform/keyboard";
import { ApiError, call } from "@/services/api/client";
import type { Member, OtpChannel, SignIn } from "@/services/api/routes";
import { z } from "@/services/validation";
import { useHold } from "@/stores/ui";
import { color } from "@/theme/tokens";

const country = "+62";
export function nationalNumber(value: string) {
  // Accept the national part, a local number and both international paste formats.
  return value.replace(/[\s()-]/g, "").replace(/^(?:\+?62)?0?(?=8|$)/, "");
}
export const phoneSchema = z
  .string()
  .transform(nationalNumber)
  .refine((value) => /^8[0-9]{7,12}$/.test(value), "Enter a valid mobile number.")
  .transform((value) => country + value);
const schema = z.object({ phone: phoneSchema, otp: z.string().optional() });
type Selection = { selectionToken: string; members: Member[] };
export function LanguageButton() {
  const other = useLocale() === "en-GB";
  return (
    <Button
      tone="quiet"
      small
      icon={Globe}
      label={other ? "Bahasa Indonesia" : "English"}
      onPress={() => language(other ? "id" : "en")}
    />
  );
}
export function Login({ onSignIn }: { onSignIn: (result: SignIn) => Promise<void> }) {
  const t = useT();
  const router = useRouter();
  const { height, fontScale } = useWindowDimensions();
  const { width, scale } = useLayout();
  const wide = width >= 880 * scale;
  const showCover = wide || (height >= 700 * scale && width >= 345 * scale);
  const [step, setStep] = useState<"send" | "verify" | "select">("send");
  const [selection, setSelection] = useState<Selection>();
  const [error, setError] = useState("");
  const [pending, setPending] = useState<typeof step>();
  const submitting = pending !== undefined;
  useHold(step !== "send" || submitting);
  const resending = pending === "send" && step === "verify";
  const [channel, setChannel] = useState<OtpChannel>("whatsapp");
  const [sent, setSent] = useState<{ number: string; until: number; limited?: boolean; via?: OtpChannel }>();
  const [remaining, setRemaining] = useState(0);
  const sending = useRef(false);
  const input = useRef<React.ComponentRef<typeof TextInput>>(null);
  const { control, handleSubmit, getValues, setValue } = useForm<z.infer<typeof schema>>({
    defaultValues: { phone: "", otp: "" },
    resolver: zodResolver(schema),
  });
  const phone = useController({ control, name: "phone" });
  const code = useController({ control, name: "otp" });
  const number = phone.field.value;
  const verifying = step === "verify";
  const field = verifying ? code.field : phone.field;
  const cooldown = sent?.number === number ? remaining : 0;
  const delivered = sent?.number === number ? sent.via : undefined;
  const waitLabel = sent?.limited
    ? t("Try again in {{time}}", { time: duration(cooldown) })
    : t("Resend in {{seconds}}s", { seconds: cooldown });
  const medium = (delivered ?? channel) === "sms" ? "SMS" : "WhatsApp";
  useEffect(() => {
    if (!sent) return;
    function update() {
      const seconds = Math.max(0, Math.ceil(((sent?.until ?? 0) - Date.now()) / 1000));
      setRemaining(seconds);
      if (!seconds) clearInterval(timer);
    }
    const timer = setInterval(update, 1000);
    update();
    return () => clearInterval(timer);
  }, [sent]);
  useLayoutEffect(() => {
    if (step === "verify") input.current?.focus();
  }, [step]);
  const submit = (memberId?: string, stage = step) =>
    handleSubmit(async (values) => {
      if (sending.current || (stage === "send" && cooldown > 0)) return;
      const otp = values.otp ?? "";
      if (stage === "verify" && !/^\d{4}$/.test(otp)) {
        setError(t("Enter the four-digit code."));
        input.current?.focus();
        return;
      }
      sending.current = true;
      let signedIn = false;
      setPending(stage);
      setError("");
      try {
        const body =
          stage === "select"
            ? { selectionToken: selection?.selectionToken ?? "", memberId: memberId ?? "" }
            : stage === "verify"
              ? { phone: values.phone, otp }
              : { phone: values.phone, channel };
        const data = await call("authenticate", { path: { stage }, body });
        if (data.sent) {
          setChannel(data.channel ?? channel);
          setSent({ number, until: Date.now() + 60000, via: data.channel ?? channel });
          setRemaining(60);
          setValue("otp", "");
          setStep("verify");
        } else if (data.selectionToken && data.members) {
          setSent((previous) => previous && { ...previous, via: undefined });
          setSelection({ selectionToken: data.selectionToken, members: data.members });
          setStep("select");
        } else if (data.name !== undefined) {
          await onSignIn({ ...data, name: data.name });
          // SessionGate replaces this form on success. Keep it busy until then.
          signedIn = true;
        } else throw new ApiError(401);
      } catch (e) {
        if (
          stage === "send" &&
          e instanceof ApiError &&
          e.status === 429 &&
          Number.isSafeInteger(e.retryAfter) &&
          e.retryAfter > 0
        ) {
          // The gateway applies the same number quota to SMS and WhatsApp.
          // Keep an already delivered code usable while waiting to resend.
          setSent({ number, until: Date.now() + e.retryAfter * 1000, limited: true, via: delivered });
          setRemaining(e.retryAfter);
          return;
        }
        setError(
          e instanceof ApiError && e.status === 403 && stage === "verify"
            ? t("Check the code and your myPlan access.")
            : problem(e),
        );
      } finally {
        if (!signedIn) {
          sending.current = false;
          setPending(undefined);
        }
      }
    })();
  const back = () => {
    setStep("send");
    setError("");
    setValue("otp", "");
    setSelection(undefined);
    requestAnimationFrame(() => input.current?.focus());
  };
  const welcome = showCover ? (
    <View
      style={{
        overflow: "hidden",
        borderRadius: wide ? 26 : 19,
        backgroundColor: color.mist,
        width: wide ? "48%" : "100%",
        aspectRatio: wide ? 1.07 : 2.34,
        padding: wide ? 32 : 16,
      }}
    >
      <Landscape tall={wide} />
      <Mark large />
    </View>
  ) : (
    <Mark large />
  );
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: color.page }]}>
      <FormScroll
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{ flexGrow: 1, padding: 20 }}
        {...keyboardSpace(Math.min(height * 0.36, (step === "send" ? 220 : 166) * fontScale))}
      >
        {step === "send" && (
          <View style={{ alignItems: "flex-end" }}>
            <LanguageButton />
          </View>
        )}
        <View
          style={[
            styles.center,
            {
              flexBasis: "auto",
              flexShrink: 0,
              paddingHorizontal: 2,
              paddingBottom: step === "send" ? 12 : 44,
              paddingTop: step === "send" ? 12 : 0,
              alignSelf: "center",
              width: "100%",
              maxWidth: 992,
              flexDirection: wide ? "row" : "column",
              gap: wide ? 54 : 0,
            },
          ]}
        >
          {wide && welcome}
          <Reveal
            scene={step}
            horizontal
            distance={step === "send" ? -22 : 22}
            duration={275}
            style={{ width: "100%", flexShrink: wide ? 1 : 0, maxWidth: 388, gap: step === "send" ? 20 : 16 }}
          >
            <View style={{ gap: step === "send" ? 24 : 12 }}>
              {step === "send" ? (
                !wide && welcome
              ) : (
                <Button
                  tone="quiet"
                  small
                  icon={ArrowLeft}
                  label={t("Change number or delivery method")}
                  style={{ alignSelf: "flex-start", paddingHorizontal: 0 }}
                  onPress={back}
                  disabled={submitting}
                />
              )}
              <View style={{ gap: 6 }}>
                <Text accessibilityRole="header" variant="title">
                  {step === "send"
                    ? t("Sign in")
                    : step === "verify"
                      ? t("Enter your code")
                      : t("Choose your profile")}
                </Text>
                <Text muted>
                  {step === "send"
                    ? t("Use your registered phone number.")
                    : step === "verify"
                      ? t("Enter the code sent via {{channel}} to {{phone}}.", {
                          channel: medium,
                          phone: country + getValues("phone"),
                        })
                      : t("Choose the member who will prepare this service.")}
                </Text>
              </View>
            </View>
            {/* Retain the same native input through the phone-to-code transition.
                Each step still owns a distinct form value and autofill hint. */}
            {step !== "select" && (
              <Field
                ref={(el) => {
                  input.current = el;
                  field.ref(el);
                }}
                label={t(verifying ? "Verification code" : "Phone number")}
                prefix={verifying ? "" : country}
                accessibilityLabel={t(verifying ? "Verification code" : "Phone number, Indonesia +62")}
                testID={field.name}
                accessibilityState={{ busy: submitting, disabled: submitting }}
                submitBehavior="submit"
                keyboardType="number-pad"
                autoComplete={verifying ? otpHint(channel === "sms") : "tel"}
                textContentType={verifying ? "oneTimeCode" : "telephoneNumber"}
                placeholder={verifying ? undefined : "812…"}
                maxLength={verifying ? 4 : undefined}
                style={verifying ? { fontSize: 22, letterSpacing: 8 } : undefined}
                onSubmitEditing={() => void submit()}
                value={field.value ?? ""}
                onChangeText={(value) => {
                  if (!sending.current)
                    field.onChange(verifying ? value.replace(/\D/g, "") : nationalNumber(value));
                }}
                error={
                  !verifying && phone.fieldState.error ? t(phone.fieldState.error.message ?? "") : undefined
                }
              />
            )}
            {step === "send" && (
              <View style={styles.tight}>
                <Text variant="label">{t("Send via")}</Text>
                <Choices
                  fill
                  label={t("Send via")}
                  disabled={submitting}
                  options={[
                    { id: "whatsapp", label: "WhatsApp" },
                    { id: "sms", label: "SMS" },
                  ]}
                  value={channel}
                  onChange={setChannel}
                />
              </View>
            )}
            {error ? (
              <Notice tone="fault">{error}</Notice>
            ) : step !== "select" && sent?.limited && cooldown > 0 ? (
              <Notice tone="wait">{t("Too many code requests for this number.")}</Notice>
            ) : null}
            {step === "select" ? (
              selection?.members.map((m) => (
                <Row key={m.id} disabled={submitting} label={m.name} onPress={() => void submit(m.id)}>
                  <Text style={styles.fill}>{m.name}</Text>
                  <CaretRight />
                </Row>
              ))
            ) : (
              <Button
                tone={step === "send" && delivered && cooldown > 0 ? "quiet" : "primary"}
                stretch
                style={{ minHeight: 50 }}
                testID="submit-login"
                label={
                  submitting && !resending
                    ? t(pending === "send" ? "Sending code…" : "Signing in…")
                    : step === "send"
                      ? cooldown > 0
                        ? waitLabel
                        : t("Send verification code")
                      : t("Sign in")
                }
                disabled={resending || (step === "send" && cooldown > 0)}
                busy={submitting && !resending}
                end={step === "send" && cooldown > 0 ? undefined : ArrowRight}
                onPress={() => void submit()}
              />
            )}
            {step === "send" && delivered && (
              <Button
                tone={cooldown > 0 ? "primary" : "secondary"}
                stretch
                label={t("Enter code from {{channel}}", { channel: medium })}
                disabled={submitting}
                onPress={() => {
                  setChannel(delivered);
                  setError("");
                  setStep("verify");
                }}
              />
            )}
            {step === "verify" && (
              <Button
                small
                tone="quiet"
                busy={resending}
                label={
                  resending
                    ? t("Sending code…")
                    : cooldown
                      ? waitLabel
                      : t("Resend via {{channel}}", { channel: medium })
                }
                disabled={cooldown > 0 || submitting}
                onPress={() => void submit(undefined, "send")}
              />
            )}
          </Reveal>
        </View>
        {step === "send" && (
          <View style={{ alignItems: "center" }}>
            <Button
              tone="quiet"
              icon={Lock}
              small
              label={t("Admin access")}
              onPress={() => router.push("/admin")}
            />
          </View>
        )}
      </FormScroll>
    </SafeAreaView>
  );
}
