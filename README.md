<p align="center">
  <img src="App/Assets/AppIcon.png" width="112" height="112" alt="Mono app icon">
</p>

<h1 align="center">Mono</h1>

<p align="center"><strong>Live ASCII wallpapers for macOS.</strong></p>

<p align="center">
  <a href="https://github.com/mvaishak/mono/releases"><img src="https://img.shields.io/github/downloads/mvaishak/mono/total?label=release%20downloads" alt="GitHub all releases"></a>
</p>

Put drifting contours, rippling type, or ribbons of light on your Mac desktop. Mono is a menu bar app that brings 25 procedural scenes from the Asciify gallery to macOS. Click **#** in the menu bar to open the app. Switch scenes, send a pulse through a supported preset, or build a look from your own palette and glyphs.

The artwork renders locally in WebKit and works offline after building. Clicks pass through to your desktop. When you turn the live wallpaper off or quit, macOS shows its current system wallpaper.

![A macOS desktop with the Dock visible, cycling through live Thermal Ribbons, Shader Topo, and Thermal Prism wallpapers](docs/desktop-shuffle.gif)

*Thermal Ribbons, Shader Topo, and Thermal Prism by Asciify, rendered live for this desktop demo.*

## Download Mono

[Download Mono for macOS](https://github.com/mvaishak/mono/releases/latest/download/Mono-macOS.dmg) for Apple silicon and Intel Macs running macOS 14 or later. Open the DMG, drag **Mono** into **Applications**, then click **#** in the menu bar to pick a wallpaper.

The GitHub build is ad hoc signed and has no Apple notarization. macOS may flag it on first launch. Animated Lock Screen support is experimental and requires macOS 26 or 27.

## Build and run

You’ll need **macOS 14 or later**, **Xcode 16 or later** or its Command Line Tools (Swift 6), and **Node.js 18 or later** with npm.

```sh
npm ci
npm run build
open "build/Mono.app"
```

The build produces an ad hoc-signed app for your Mac’s architecture. You can move it to Applications. Click **#** in the menu bar to open the app. Pick a preset in **Appearance** or pause playback in **Playback**.

## Make it yours

| I want to… | Where to go |
| --- | --- |
| Give Thermal Ribbons a different palette, or try Braille, dots, or film grain | **Settings → Appearance**. Finishes and render styles vary by preset. |
| Use a config from the gallery | **Settings → Custom**. Paste the gallery’s JSON config and choose **Apply JSON**. Clear the config to return to Appearance settings. |
| React to mouse movement | **Settings → Playback → Respond to pointer**. **Send a Pulse** in Playback triggers an effect in supported presets. |
| Show the current scene on the Lock Screen | Choose **Playback → Lock Screen → Set Still Wallpaper**. This sets a still frame as the macOS wallpaper on every connected display, including displays without live playback. |
| Pick monitors or start at login | **Settings → Playback**. Choose the main display, selected displays, or all displays. Monitor selections are remembered when a screen disconnects. |
| Adjust the cost of animation | **Settings → Playback → Performance**. Set frame rate and resolution independently, and choose whether to allow CPU fallback. |

Playback starts on the main display at **12 FPS** and **Efficient** resolution (up to 1.2 million render pixels per display). **Economy** caps it at 250,000. **Standard** uses one pixel per desktop point and **Retina** uses the display scale up to the renderer’s cap. Low Power Mode selects Economy. Pause and macOS Reduce Motion hold a still frame and release the live renderer. [Performance measurements](PERFORMANCE.md)

For desktops in other Spaces, use **Show on all Spaces** in macOS Wallpaper settings. With the still option, the app plays the live scene on the desktop and sends a still image to macOS for the Lock Screen. [Apple’s wallpaper settings guide](https://support.apple.com/guide/mac-help/mchlp1103/mac)

## Experimental animated Lock Screen

The current Mono DMG includes the wallpaper extension for macOS 26 and 27. To include it in a source build, run `ASCIIFY_EXPERIMENTAL_LOCK_SCREEN=1 npm run build`. This build needs Xcode with the macOS 26 SDK or newer, Python 3, and internet access the first time it fetches the pinned extension source.

Turn on **Playback → Lock Screen → Follow preset with animation**. When the first clip is ready, choose **Follow Mono** in macOS Wallpaper settings and turn on **Show on all Spaces** to use it on every display. This system choice is a one-time setup.

Changes to the preset, appearance, frame limit, or render resolution generate a short Lock Screen preview first, followed by a 12-second loop. Both use the same performance settings as desktop playback, including Economy in Low Power Mode, with pointer input disabled. A single loop sized for the largest render target plays on all displays. Turning off Follow stops updates. To switch back to a still, choose **Set Still Wallpaper**. The extension uses private macOS wallpaper APIs, so OS updates can affect availability. [Phosphene wallpaper extension](https://github.com/muqiralabs/phosphene-livewallpaper)

The status at the bottom of the app shows when the preview and full loop are ready. Up to three recent finished loops are kept locally, so returning to the same preset and playback settings can reuse its loop immediately.

## Develop and package

```sh
npm test
ASCIIFY_UNIVERSAL=1 npm run build
```

The tests cover Swift settings and display selection, plus JavaScript frame scheduling. The universal build targets Apple Silicon and Intel Macs on macOS 14 and later.

For distribution, build with `ASCIIFY_SIGN_IDENTITY` set to your Developer ID Application identity, notarize the app, and package the notarized bundle:

```sh
ditto -c -k --sequesterRsrc --keepParent \
  "build/Mono.app" "build/Mono-macOS.zip"
```

## Credits

**ayangabryl and the Asciify project** created the engine, the background gallery, and the procedural presets this app renders. Mono is an independent macOS integration. The native desktop host, display controls, and playback settings live in this repository. [Asciify background gallery](https://asciify.org/backgrounds) · [Asciify engine source](https://github.com/ayangabryl/asciify-engine)

The app pins `asciify-engine` 5.1.36 and applies a local build-time shader optimization for the thermal presets. The engine retains its upstream MIT license. [Engine license](LICENSES/asciify-engine.txt) · [Third-party notices](THIRD_PARTY.md)
