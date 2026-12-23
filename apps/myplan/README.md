# myPlan

The stores and the web page call it **myPlan: Worship & Service**; the phone shows **myPlan**. The person in charge
of a service builds one rundown for one booth. Web, iPhone, iPad and Android share the same screens, rules, texts and
data, so a feature changes here once.

## Run the web app without church data

You need Node 26, pnpm 12.23.0 and Python 3.13 or a compatible version. Run this from `apps/myplan`:

```sh
venv=$(mktemp -d)
python3 -m venv "$venv"
. "$venv/bin/activate"
python -m pip install -r ../../gateway/requirements.txt -r tests/requirements.txt
pnpm install --frozen-lockfile
pnpm exec playwright install chromium
pnpm build:web
python -u tests/server.py --port 18745 --sources
```

Open `http://127.0.0.1:18745/`. Sign in with `phone` and `otp` from [the local example](tests/service.json); **+62** is
already filled in. The WhatsApp and SMS buttons use a stand-in identity service in this test server. The aiohttp
gateway, SQLite, the access checks and the file storage are the real ones, on your computer. `--sources` adds test
sources for Drive and Canva. Without it you can also test Drive files through the system file picker. Control-C stops
the server. It uses a temporary folder and listens on loopback only.

## Change the interface in a simulator or on a phone

Set `MYPLAN_LOCAL_TEST=1` and `MYPLAN_TEST_UPDATES=0`. Set `MYPLAN_TEST_UPDATES=1` only to test local over-the-air
updates. The normal configuration points at `https://plan.gkbj.org`. In an Android test emulator, forward port 18745
to the same local port.

## One place for each change

| Task                      | Shared implementation and what to check                                                                                                                                                                                                                                                                                                                           |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sign in and manage access | [auth](src/features/auth/): phone number, choice of channel, code, profile and signing out. [booths](src/features/booths/): booth pairing and private aliases. `/admin` or `/?akses=superadmin` gives and withdraws permission.                                                                                                                                   |
| Choose a schedule         | [plans](src/features/rundowns/plans.tsx) and [templates](src/features/templates/): search, history, copies, date and time. Locked parts keep pointing at their source.                                                                                                                                                                                            |
| Build the service         | [rundowns](src/features/rundowns/): timeline, segments, cards, durations, notes for the operator, search, drag, move by button, delete with confirmation and autosave. Details move from the side panel to the bottom sheet without changing the document.                                                                                                        |
| Prepare the content       | [library](src/features/library/): Library categories, search, lyrics, slide breaks, review results, song order and verses.                                                                                                                                                                                                                                        |
| Send and use files        | [attachments](src/features/attachments/): Share, the file picker, drag and drop, and import by link. A card takes a PDF, PPTX, public Canva design, picture sequence, poster or video. Keep progress, the booth's receipt and the source a card uses apart.                                                                                                       |
| Invite a speaker          | [speakers](src/features/speakers/): the same link and QR code, file versions, video positions and timer. The files are locked during Live. The guest page waits for the speaker's card before it gives control.                                                                                                                                                   |
| Check readiness           | [readiness](src/features/readiness/): one result for the badge, the card row and the next action. Check the files and the change from slide to video, also after a new revision. The [service clock](src/features/rundowns/service-clock.tsx) uses service events. The simulation and the [preview](src/features/rundowns/service-preview.tsx) never change Live. |
| Share the rundown         | [printout](src/features/rundowns/printout.ts): summary, details and CSV. The web uses the print dialog to save a PDF. Phones print or share a PDF through the system.                                                                                                                                                                                             |

[src/app](src/app/) holds the Expo Router routes, [components](src/components/) the controls, [theme](src/theme/) the
tokens and [i18n](src/i18n/) the texts. [platform](src/platform/) connects device features such as tabs, TrueSheet,
dates, keyboard, focus, files and storage. Lint refuses a platform-specific screen outside the adapters and a
`Platform` branch in a feature or route.

## Data and recovery

- HTTP and SSE are defined in [OpenAPI](../../contracts/myplan/openapi.yaml). Change that file, run `pnpm contract` and
  commit the generated result with it. Stay compatible with the releases people still have installed.
- The [gateway](../../gateway/myplan.py) checks the one-time code of the identity service, the church, the permission
  and the booth pairing. The web session uses an HttpOnly cookie and an Origin check. On a phone, SecureStore keeps the
  session for the API and SSE headers. Registration and device sessions do not expire on the server. After 12 hours the
  offline copy of the identity needs an online check. An operator can disconnect a device per booth, and signing out
  ends the session. Withdrawing a permission ends every session of that person. Never put a token, a guest link or
  content in a log or a Sentry report.
- TanStack Query keeps request results. [sync](src/services/sync/) merges revisions with local work per account,
  church, booth, document and tab. Zustand keeps interface choices. After a lost connection, get the newest state and
  check the access again before you send. SSE signals changes. A WebSocket connects the gateway to the core.
- IndexedDB on the web and OP-SQLite on phones keep pending work apart from the cache. Phone preferences use MMKV. An
  old web draft, also one per tab, comes back on the same origin. In a conflict, review the fields that differ. The
  booth's core decides what is accepted for the screens.
- [Transfers](../../gateway/plan_uploads.py) check the identity, the last position and the SHA-256, and a device can go
  on when it is active again. If the local copy is gone or the file permission ended, pick the same file again. A
  transfer left alone for 72 hours can be removed. Keep the previous version until the new one passes its checks.
- Import by Google Drive link needs `MP_GOOGLE_DRIVE_API_KEY_FILE` or `MP_GOOGLE_DRIVE_API_KEY` in the gateway, the
  required scan, and a file that allows downloads. Google Slides become a still PDF. Canva depends on what the booth
  can do and on the gateway worker `MP_PLAN_CANVA_WORKER`. Never put a provider key in the app.

## Check a change on three targets

[ci.sh](scripts/ci.sh) is the reference for tools and order. For shared data, follow the
[protobuf file](../../api/proto/mypresenter/api/v1/api.proto) and what the booth stores. `x-booth` in
[OpenAPI](../../contracts/myplan/openapi.yaml) maps those messages to HTTP and SSE: `booth` marks a field that is not
edited through this contract, `local` one that the gateway adds or that only rundowns have in a schema that templates
use too.

Run `pnpm test:parity` from `apps/myplan` after you install what `ci.sh` uses, including Flutter, Dart, Rust and
FFmpeg. It compares generated code without overwriting it. Tests on the [shared examples](../../contracts/myplan/)
check order, times and reopening in both apps. The integration test writes through the operator API and the planner API
in turn, on a new database.

When the contract changes, update the examples and the tests for the changed behaviour. `pnpm contract` writes the
TypeScript. For a protobuf change run `cargo run --locked --manifest-path tools/api-codegen/Cargo.toml -- --dart` from
the root. Commit the source and the generated files together.

**The checks run on your computer**, before the code reaches GitHub. Turn the hook on once per clone with
`git config core.hooksPath .githooks`. A push that changes myPlan, the gateway or a contract runs
[ci.sh](scripts/ci.sh). `bash scripts/ci.sh full` adds the Flutter parity test, a real booth and Chromium.

To run the parts one by one:

```sh
(cd ../../ui && flutter pub get --enforce-lockfile)
python -m unittest discover -s ../../gateway -p 'test_*.py'
pnpm lint
pnpm test:release
mkdir -p artifacts
pnpm test --json --outputFile=artifacts/components.json
```

Commit your changes before you test recovery. From that commit `pnpm test:updates` makes a version to compare with in
`dist/baseline`, with button radius 8, and prepares a test update for both phones. Use it for local tests only.

```sh
pnpm build:web
pnpm test:updates
pnpm test:parity --with-browser
MYPLAN_TEST_UPDATES=1 pnpm test:web
node scripts/report.mjs web
```

- [check-booth.sh](scripts/check-booth.sh) uses Linux, Rust, FFmpeg 8.1 with its shared libraries, PDFium and software
  Vulkan. Set `FFMPEG_DIR`, or give `RUNNER_TEMP` for a checked download. The booth uses a new database and no outputs.
  Calls to outside services stay simulated.
- `MYPLAN_QA_PORT=18745 node scripts/measure.mjs` measures three cold starts in Chromium at 1366 px, against a local
  server you just started.
- On each phone runner use an **exact copy** of `dist/ota` from the web job and an empty test device, never one in use.
  Make a Release build with the test flags before the first installation, or when the fingerprint changes. For iOS set
  `MYPLAN_SIMULATOR` to its own UDID and run `bash scripts/verify-ios.sh build`. For Android run
  `pnpm exec expo prebuild --platform android --no-install` and then
  `(cd android && ./gradlew -PreactNativeArchitectures=x86_64 :app:assembleRelease)`. Use the Android SDK and JDK 17, or
  Xcode and CocoaPods.
- Run `bash scripts/ci-device.sh ios "$MYPLAN_SIMULATOR"` or `bash scripts/ci-device.sh android "$ANDROID_SERIAL"` on
  its runner. It uses port 18753 from `tests/service.json`, so a development bridge on port 18745 stays up. Maestro
  checks the interface and the system Share menu. The test app is `org.gkbj.myplan.test`.
- Put the three JSON files from `artifacts/reports/` together in a checkout of the same commit and run
  `node scripts/report.mjs combine`. `artifacts/verification.json` holds the result. The same scenarios check labels,
  validation, radius 8 and 12, the SMS code, editing, readiness, preview, export, import, two PDF checksums and the
  chosen version. The phone tests also check going back to the built-in version and installing the update again. A
  difference in identity, contract, capability, evidence or result holds back the whole candidate.
