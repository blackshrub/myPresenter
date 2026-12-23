import { Redirect, useLocalSearchParams } from "expo-router";
export default function Index() {
  const { akses } = useLocalSearchParams<{ akses?: string }>();
  return <Redirect href={akses === "superadmin" ? "/admin" : "/rundowns"} />;
}
