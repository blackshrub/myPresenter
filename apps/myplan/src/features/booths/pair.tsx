import { zodResolver } from "@hookform/resolvers/zod";
import { useState } from "react";
import { Controller, useForm } from "react-hook-form";
import { View } from "react-native";
import { Button, Field, Notice, styles, Text } from "@/components/controls";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { call, isUnauthorized } from "@/services/api/client";
import type { Booth } from "@/services/api/routes";
import { z } from "@/services/validation";
import { revalidate } from "../auth/session";

export const pairSchema = z.object({
  accessId: z
    .string()
    .transform((s) => s.replace(/[\s-]/g, "").toUpperCase())
    .pipe(z.string().regex(/^(?:[A-Z0-9]{6}|[A-Z0-9]{12,24})$/, "Enter the 6-character access ID.")),
  passcode: z.string().regex(/^(?:\d{4}|\d{6,12})$/, "Enter the 4-digit passcode."),
});
export function Pair({ onPair }: { onPair: (booths: Booth[], id: string) => void }) {
  const t = useT();
  const [error, setError] = useState("");
  const {
    handleSubmit,
    control,
    formState: { isSubmitting },
  } = useForm({ defaultValues: { accessId: "", passcode: "" }, resolver: zodResolver(pairSchema) });
  const submit = handleSubmit(async (body) => {
    setError("");
    try {
      const booths = await call("pair", { body });
      onPair(booths, booths.find((booth) => booth.paired)?.id ?? body.accessId);
    } catch (e) {
      if (isUnauthorized(e)) {
        await revalidate();
        setError(t("Check the access ID and passcode in myPresenter."));
      } else setError(problem(e));
    }
  });
  return (
    <View style={styles.stack}>
      <Text muted>
        {t("Enter the access ID and passcode from Booth access in myPresenter. Older codes still work.")}
      </Text>
      <Controller
        control={control}
        name="accessId"
        render={({ field, fieldState }) => (
          <Field
            ref={field.ref}
            autoCapitalize="characters"
            autoCorrect={false}
            label={t("Access ID")}
            testID="access-id"
            value={field.value}
            onChangeText={field.onChange}
            error={fieldState.error && t(fieldState.error.message ?? "")}
          />
        )}
      />
      <Controller
        control={control}
        name="passcode"
        render={({ field, fieldState }) => (
          <Field
            ref={field.ref}
            secureTextEntry
            keyboardType="number-pad"
            label={t("Passcode")}
            testID="passcode"
            value={field.value}
            onChangeText={field.onChange}
            onSubmitEditing={() => void submit()}
            error={fieldState.error && t(fieldState.error.message ?? "")}
          />
        )}
      />
      {error ? <Notice tone="fault">{error}</Notice> : null}
      <Button tone="primary" label={t("Connect booth")} onPress={() => void submit()} busy={isSubmitting} />
    </View>
  );
}
