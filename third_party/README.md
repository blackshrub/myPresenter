# Changed copies of two libraries

The renderer always uses the newest wgpu (owner, 24 Dec 2026). A library that shares its GPU device must use the same version, and these two follow later than we do. Each folder is the published crate with only the changes that the newer wgpu needs. `[patch.crates-io]` in `renderer/Cargo.toml` and `core/Cargo.toml` puts them in place.

| Folder | Published crate | Changed for |
| --- | --- | --- |
| `gpu-video` | [gpu-video 0.5.0](https://crates.io/crates/gpu-video), MIT, Software Mansion | wgpu 31 |
| `vmx` | [vmx 0.3.1](https://crates.io/crates/vmx), MIT, Mikansei Laboratory | wgpu 31 |

Remove a folder and its patch line when a new release of that crate uses our wgpu version. `node tools/wgpu.mjs` tells when.
