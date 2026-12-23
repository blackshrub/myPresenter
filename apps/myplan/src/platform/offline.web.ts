// Transactions resolve on commit, including errors raised after a successful put.
export type Bucket = "work" | "cache" | "files";
let opening: Promise<IDBDatabase> | undefined;
function database() {
  if (!opening)
    opening = new Promise<IDBDatabase>((resolve, reject) => {
      const request = indexedDB.open("myplan", 1);
      request.onupgradeneeded = () => {
        for (const bucket of ["work", "cache", "files"]) request.result.createObjectStore(bucket);
      };
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
      request.onblocked = () => reject(Error("Storage busy"));
    }).catch((error) => {
      opening = undefined;
      throw error;
    });
  return opening;
}

async function transaction<T>(
  bucket: Bucket,
  mode: IDBTransactionMode,
  run: (store: IDBObjectStore, finish: (result: T) => void) => void,
) {
  const db = await database();
  return new Promise<T>((resolve, reject) => {
    const tx = db.transaction(bucket, mode);
    let value: T;
    tx.oncomplete = () => resolve(value);
    tx.onabort = () => reject(tx.error);
    tx.onerror = () => reject(tx.error);
    run(tx.objectStore(bucket), (result) => {
      value = result;
    });
  });
}
export const read = <T>(bucket: Bucket, key: string) =>
  transaction<T | undefined>(bucket, "readonly", (store, finish) => {
    const request = store.get(key);
    request.onsuccess = () => finish(request.result);
  });
export const put = <T>(bucket: Bucket, key: string, value: T) =>
  transaction<void>(bucket, "readwrite", (store) => {
    store.put(value, key);
  });
export const remove = (bucket: Bucket, key: string, at?: number) =>
  transaction<void>(bucket, "readwrite", (store) => {
    if (at === undefined) {
      store.delete(key);
      return;
    }
    const request = store.get(key);
    request.onsuccess = () => {
      if (request.result?.at === at) store.delete(key);
    };
  });
function prefixRange(prefix: string) {
  return IDBKeyRange.bound(prefix, `${prefix}\uffff`);
}
export const entries = <T>(bucket: Bucket, prefix: string) =>
  transaction<[string, T][]>(bucket, "readonly", (store, finish) => {
    const list: [string, T][] = [];
    const request = store.openCursor(prefixRange(prefix));
    request.onsuccess = () => {
      const cursor = request.result;
      if (!cursor) {
        finish(list);
        return;
      }
      list.push([String(cursor.key), cursor.value]);
      cursor.continue();
    };
  });
export const removeAll = (bucket: Bucket, prefix: string) =>
  transaction<void>(bucket, "readwrite", (store) => {
    store.delete(prefixRange(prefix));
  });
