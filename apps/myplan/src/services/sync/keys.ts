import { randomUUID } from "expo-crypto";
export const uid = () => randomUUID().replaceAll("-", "");
export const visit = uid();
export const lifetime = 72 * 3600 * 1000;
export const scope = (account: string, booth: string) => `${account}:${booth}:`;
