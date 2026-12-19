# Third-party notices

## Asciify engine and background gallery

ASCII Wallpaper Engine renders the generative backgrounds from Asciify using `asciify-engine` 5.1.36. The engine, gallery, preset artwork, and catalog descriptions are credited to ayangabryl and the Asciify project. This repository is an independent macOS integration. The Asciify name identifies the upstream project and dependency. [Asciify engine](https://github.com/ayangabryl/asciify-engine) · [Asciify gallery](https://asciify.org/backgrounds)

The pinned npm package is MIT licensed, copyright © 2026 ayangabryl. The build generates the catalog and bundles the renderer from that package. It modifies an upstream shader at build time to optimize the thermal presets and preserves the upstream license. The app bundle carries the package’s license, third-party component notices, and supplemental license texts in `Contents/Resources`. [Pinned package](https://registry.npmjs.org/asciify-engine/5.1.36) · [Upstream MIT license](LICENSES/asciify-engine.txt)

## Build tooling

esbuild 0.28.2, copyright © 2020 Evan Wallace, is used to build the JavaScript bundle. The app does not ship the esbuild tool. [esbuild license](https://github.com/evanw/esbuild/blob/v0.28.2/LICENSE.md)
