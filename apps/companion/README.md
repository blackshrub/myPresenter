# companion-module-gkbj-mypresenter

The [Bitfocus Companion](https://bitfocus.io/companion) module for [myPresenter](https://mypresenter.gkbj.org/), free presentation software for churches. [HELP.md](companion/HELP.md) says how to connect and what the buttons do.

This module is under the [MIT licence](LICENSE). myPresenter itself is under the GPL-3.0 licence.

## Where to change it

The module is developed in [`apps/companion`](https://github.com/blackshrub/myPresenter/tree/main/apps/companion) of the myPresenter repository, beside the API it talks to. Send changes and problems there. The Bitfocus repository holds a copy of that folder for each release.

## Build and test

```sh
corepack enable
yarn install
yarn types
yarn package
```

`yarn test` runs the module against a real myPresenter engine. Set `MYPRESENTER_CORE` to its program. Without it the tests are skipped.
