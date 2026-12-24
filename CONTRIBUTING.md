# Contribute to myPresenter

Thank you for helping. Issues, pull requests, code and comments are in English, so that people from every country can follow them.

## Ways to help

- **You run a booth.** Tell us where the app slowed you down or surprised you. Say what you wanted to do, what you saw, and which version you use. Ask questions in the [discussions](https://github.com/blackshrub/myPresenter/discussions).
- **You found a mistake in the guide.** Each page of [the guide](https://mypresenter.gkbj.org/guide/) has a link that opens its text on GitHub, where you can propose the change.
- **You write code.** Take an issue with the label [`good first issue`](https://github.com/blackshrub/myPresenter/labels/good%20first%20issue) and say in the issue that you are working on it.
- **You speak another language.** The texts of the operator app are in `ui/lib/l10n/app_en.arb`. Open an issue first: a new language also needs the guide and a person who keeps it up to date.
- **You have hardware that we lack.** Tests on Intel Macs, AMD graphics cards and busy Wi-Fi networks are welcome.

Open an issue before a large change or a new feature. We prefer small, finished changes, and we say no to an option when one good default can do the work.

## How changes get in

1. Fork the repository and open a pull request against `main`.
2. A maintainer reviews it and runs every check on the project's own server. GitHub Actions is off here, so a pull request shows no automatic checks.
3. When it is ready, we merge it, and your commits keep your name.

The church keeps a few things outside this repository: Bible translations under copyright, its own song library, server addresses and release keys. The code runs without them. The [release notes](https://github.com/blackshrub/myPresenter/releases) name each contributor.

## Set up

| Tool | Version | Needed for |
| --- | --- | --- |
| Rust | The version in `rust-toolchain.toml`, which `rustup` installs by itself | Engine |
| Clang and libclang | 16 or later | FFmpeg bindings |
| FFmpeg | 8, shared libraries with headers | Video and sound |
| Flutter | 3.50.3 | Operator app |
| Python | 3.11 or later | Gateway and demo |
| Node.js and pnpm | 26 and 12.23.0 | myPlan, Remote and the site |

If your system has another FFmpeg version, unpack a shared build of FFmpeg 8 and set `FFMPEG_DIR` to its folder. On Linux you also need a Vulkan driver; the software driver of Mesa is enough for a first look.

Start the sample service:

```sh
tools/demo/run
```

After a change in Rust or Flutter, run `REBUILD=1 tools/demo/run`. To work on the operator app with hot reload, keep the demo running and start the app as a desktop window that talks to the same engine:

```sh
cd ui
flutter run -d linux -a --core -a ws://127.0.0.1:4790/api   # or -d windows, -d macos
```

## Check your change

`tools/check.sh` runs the checks. Name the parts that you touched:

| You changed | Run |
| --- | --- |
| Rust crates | `tools/check.sh rust` |
| Rust code for the Mac, checked on Linux | `tools/check.sh mac` |
| The operator app | `tools/check.sh ui` |
| The operator app together with the engine | `tools/check.sh booth` |
| The gateway | `tools/check.sh gateway` |
| myPlan or Remote | `tools/check.sh myplan` or `tools/check.sh remote` |

GitHub Actions is off in this repository, so say in the pull request which parts you ran. The timing tests need a quiet computer. If one fails alone, mention it and go on.

## Rules for the code

- Write code, comments, commit messages and documents in English. Texts that people see in the app have an English and an Indonesian version. If you do not speak Indonesian, write the English and say so in the pull request.
- The screens come first. A change must not make the engine miss a frame, and nothing may change an output unless the operator asked for it.
- Settings that a church saved must open in the next version. Some stored names are Indonesian, such as the prefix `latar:` of a background. Keep them.
- A change to `api/proto` has to stay compatible: add fields, and never reuse or renumber one.
- A new dependency needs a licence that fits GPL-3.0 and a reason in the pull request.
- Do not add song lyrics, Bible translations, pictures or music that you do not have the right to share.

## Sign off your work

Add a sign-off to each commit with `git commit -s`. With it you state the [Developer Certificate of Origin 1.1](https://developercertificate.org/): you wrote the change or have the right to pass it on under the licence of this project. That licence is `GPL-3.0-only` with the permissions in [LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md), and MIT for the Companion module in `apps/companion`. You keep the copyright to your work.

If a tool wrote part of the change, read and test it as if it were your own, and say so in the pull request.
