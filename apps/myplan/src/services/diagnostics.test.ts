import { sanitized } from "./diagnostics";

test("Diagnostics discard sensitive fields from every layer of an event", () => {
  const secret = "private-sample";
  const result = sanitized({
    type: undefined,
    event_id: secret,
    user: { username: secret },
    tags: { booth: secret },
    request: { url: secret, headers: { Authorization: secret } },
    extra: { song: secret },
    breadcrumbs: [{ message: secret }],
    message: secret,
    transaction: secret,
    exception: {
      values: [
        {
          type: "TypeError",
          value: secret,
          stacktrace: {
            frames: [{ filename: secret, function: secret, pre_context: [secret], lineno: 42, colno: 9 }],
          },
        },
      ],
    },
  });
  expect(JSON.stringify(result)).not.toContain(secret);
  expect(result?.exception?.values?.[0]).toMatchObject({
    type: "TypeError",
    stacktrace: { frames: [{ lineno: 42, colno: 9 }] },
  });
  expect(sanitized({ type: undefined, message: secret })).toBeNull();
});
