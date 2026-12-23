# Operator actions, contracts and parity

Read this before a change to an operator action, a field, the protocol or a shared payload. [AGENTS.md](../../AGENTS.md) still applies.

## Keep core actions reachable from myPresenter

- When a core feature lacks an operator control, first trace its origin. The owner rejects adding editors for features inherited from ProPresenter. Preserve existing controls, imported data and playback, and keep the decision in the operator contract and [operator decisions](../decisions.md#compatibility-with-propresenter). A new native action still needs the operator scenario below.
- Start an operator action from a control the operator can reach in the shared Flutter app. Register the outgoing field or enum value in [the operator contract](../../ui/test/operator_contract_test.dart). Exercise the control, assert its payload and observable result, and reopen saved data. For a destructive action, cover cancel, confirmation, stale data and Live. A controller method, an unmounted screen or a generated setter is insufficient.
- Keep the [0.4.8 inventory](../../contracts/presenter/0.4.8.txt) fixed. When closing a gap, replacing an old route or changing what an existing field does, add a widget scenario for that key. Link new Rust commands to their scenarios. Record an internal exception only with the specific non-operator consumer and reason, never for a missing control. Review role and platform restrictions separately.
- Run `flutter test --no-pub test/operator_contract_test.dart` from `ui/` during development. Protocol changes also require regenerating bindings and the parity checks below. The shared Web build runs this gate before packaging. A failing gate blocks release.

## Preserve myPresenter and myPlan parity

- Use [myPresenter protobuf](../../api/proto/mypresenter/api/v1/api.proto) and the booth's saved result for shared data, defaults and playback. Keep PIC permissions and the HTTP and SSE projections in [myPlan OpenAPI](../../contracts/myplan/openapi.yaml). Declare each shared message in `x-booth` and explain booth-only or gateway-only fields. Regenerate clients with `pnpm contract` in `apps/myplan`.
- For each change to a shared payload or rule, extend a shared example in [contracts/myplan](../../contracts/myplan/) and exercise it through both products: an operator edit, a PIC edit and reopening in both clients, with preserved fields, playback order and the effect of clearing optional values. Add an offline, conflict or rendered example when the change affects it.
- Run `pnpm test:parity` in `apps/myplan` for these changes (`tools/check.sh` includes it). A myPlan release also needs `apps/myplan/scripts/ci.sh full` for the same commit; [ship.sh](../../apps/myplan/scripts/ship.sh) runs it and releases. A mismatch blocks release. Do not relax a comparison or replace the real booth with a test double to make it pass.
