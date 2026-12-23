/** Both platforms hand the data of a silent push to the task as a JSON string. */
export function isUpdateReady(data: unknown) {
  try {
    const value = typeof data === "string" ? JSON.parse(data) : data;
    return value?.type === "ota_ready";
  } catch {
    return false;
  }
}
