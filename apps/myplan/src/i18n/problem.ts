import { ApiError } from "@/services/api/client";
import { SessionError } from "@/services/session-error";
import { t } from "./index";

export function retryNotice(until: number) {
  return t("myPlan will retry at {{time}}.", {
    time: `${new Date(until + 7 * 3600000).toISOString().slice(11, 19)} WIB`,
  });
}

export function problem(error: unknown) {
  if (error instanceof SessionError) return t(error.message);
  if (!(error instanceof ApiError)) return t("Check your internet connection and try again.");
  const common: Record<number, string> = {
    400: "Check the information and try again.",
    401: "Your session ended. Sign in again.",
    403: "Ask your team administrator for access.",
    404: "This item is no longer available.",
    409: "The booth copy changed. Review the latest version.",
    413: "The file is too large or storage is full.",
    415: "Choose a supported file type.",
    422: "The booth could not use this content. Check the file or text.",
    423: "This rundown is Live. Wait until the operator ends Live.",
    429: "Too many requests. Try again later.",
    503: "The service is unavailable. Try again later.",
  };
  const message = error.message;
  if (error.status === 403 && message.startsWith("Open Share in Google Drive."))
    return t(
      "Open Share in Google Drive. Select Anyone with the link and Viewer. Allow downloads, then try again.",
    );
  if (message && !/^\d{3}:/.test(message) && ![401, 403, 429].includes(error.status)) return t(message);
  return t(common[error.status] ?? "myPlan could not complete this request. Try again.");
}
