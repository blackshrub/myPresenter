# myPresenter operator UI

Flutter (3.50 or newer) on the widgets layer. Talks to the core over its
WebSocket API in protobuf.

    flutter run -d windows                        # the core on this computer, ws://127.0.0.1:4710/api
    flutter run -d windows -a --core -a ws://host:port/api -a --lang -a id
    flutter build web --base-href / --no-web-resources-cdn

    flutter test                                  # widget, layout, client and golden tests
    flutter test --update-goldens test/golden_test.dart   # Linux renders; review the images
    MYPRESENTER_CORE=<release>/mypresenter MYPRESENTER_LIBRARY=<library.json> \
      flutter test test/integration               # against the real core
    MYPRESENTER_CORE=... MYPRESENTER_LIBRARY=... \
      flutter test integration_test -d windows    # the app's window: previews as textures (Windows)

The monitors show the core's previews as textures on Windows and as small images in the browser.
The monitors show the slide's words when a preview is unavailable.

Serve the Web build at the root of `presenter.gkbj.org`. The access form uses the same origin for `POST /access/session`
and the binary WebSocket at `/access/core`. The session endpoint sets the cookie and returns HTTP 204
when it grants access. The production gateway authorizes each action.

Generated code, committed: `lib/api/pb/` (from the repo root:
`cargo run --manifest-path tools/api-codegen/Cargo.toml -- --dart`), `lib/design/tokens.g.dart`
(`dart run tool/gen_tokens.dart`), `lib/l10n/strings*.dart` (`flutter gen-l10n`).

`bench/` holds the measurements behind the state-management and preview choices.
