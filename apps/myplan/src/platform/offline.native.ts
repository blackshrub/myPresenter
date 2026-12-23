import { open } from "@op-engineering/op-sqlite";
export type Bucket = "work" | "cache" | "files";
const db = open({ name: "myplan.sqlite" });
db.executeSync(
  "CREATE TABLE IF NOT EXISTS entries (kind TEXT NOT NULL, key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (kind,key))",
);

export async function read<T>(bucket: Bucket, key: string): Promise<T | undefined> {
  const row = (await db.execute("SELECT value FROM entries WHERE kind=? AND key=?", [bucket, key])).rows[0];
  return row ? JSON.parse(String(row.value)) : undefined;
}
export async function put<T>(bucket: Bucket, key: string, value: T) {
  await db.execute("INSERT OR REPLACE INTO entries VALUES(?,?,?)", [bucket, key, JSON.stringify(value)]);
}
export async function remove(bucket: Bucket, key: string, at?: number) {
  if (at === undefined) await db.execute("DELETE FROM entries WHERE kind=? AND key=?", [bucket, key]);
  else
    await db.execute("DELETE FROM entries WHERE kind=? AND key=? AND json_extract(value,'$.at')=?", [
      bucket,
      key,
      at,
    ]);
}
export async function entries<T>(bucket: Bucket, prefix: string): Promise<[string, T][]> {
  const result = await db.execute(
    "SELECT key,value FROM entries WHERE kind=? AND key>=? AND key<? ORDER BY key",
    [bucket, prefix, `${prefix}\uffff`],
  );
  return result.rows.map((row) => [String(row.key), JSON.parse(String(row.value))]);
}
export async function removeAll(bucket: Bucket, prefix: string) {
  await db.execute("DELETE FROM entries WHERE kind=? AND key>=? AND key<?", [
    bucket,
    prefix,
    `${prefix}\uffff`,
  ]);
}
