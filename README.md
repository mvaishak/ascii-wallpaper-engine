<p align="center">
  <img src="App/Assets/AppIcon.png" width="112" height="112" alt="ASCII Wallpaper Engine app icon">
</p>

<h1 align="center">ASCII Wallpaper Engine</h1>

<p align="center"><strong>Live ASCII art behind your desktop icons.</strong></p>

<p align="center">
  <a href="https://github.com/mvaishak/ascii-wallpaper-engine/releases"><img src="https://img.shields.io/github/downloads/mvaishak/ascii-wallpaper-engine/total?label=release%20downloads" alt="GitHub all releases"></a>
</p>

Put drifting contours, rippling type, or ribbons of light on your Mac desktop. ASCII Wallpaper Engine is a menu bar app that brings 25 procedural scenes from the Asciify gallery to macOS. Switch scenes from the **#** menu, send a pulse through a supported preset, or build a look from your own palette and glyphs.

The artwork renders locally in WebKit and works offline after building. Clicks pass through to your desktop, and your regular macOS wallpaper reappears when you turn the live wallpaper off or quit.

![Thermal Ribbons, with green and violet strands crossing a dark background](docs/thermal-ribbons.jpg)

*Thermal Ribbons by Asciify, rendered with the Gradient finish and Thermal Violet palette.*

## Build and run

You’ll need **macOS 14 or later**, **Xcode 16 or later** or its Command Line Tools (Swift 6), and **Node.js 18 or later** with npm.

```sh
npm ci
npm run build
open "build/ASCII Wallpaper Engine.app"
```

The build produces an ad hoc-signed app for your Mac’s architecture. You can move it to Applications. Look for **#** in the menu bar to pick a preset, pause playback, or open Settings.

## Make it yours

| I want to… | Where to go |
| --- | --- |
| Give Thermal Ribbons a different palette, or try Braille, dots, or film grain | **Settings → Appearance**. Finishes and render styles vary by preset. |
| Use a config from the gallery | **Settings → Custom**. Paste the gallery’s JSON config and choose **Apply JSON**. Select a menu bar preset or clear the config to return to Appearance settings. |
| React to mouse movement | **Settings → Playback → Respond to pointer**. **Send a Pulse** in the menu triggers an effect in supported presets. |
| Pick monitors or start at login | **Settings → Playback**. Choose the main display, selected displays, or all displays. Monitor selections are remembered when a screen disconnects. |
| Adjust the cost of animation | **Settings → Playback → Performance**. Set frame rate and resolution independently, and choose whether to allow CPU fallback. |

Playback starts on the main display at **12 FPS** and **Efficient** resolution (up to 1.2 million render pixels per display). **Economy** caps it at 250,000. **Standard** uses one pixel per desktop point and **Retina** uses the display scale up to the renderer’s cap. Low Power Mode selects Economy. Pause and macOS Reduce Motion hold a still frame and release the live renderer. [Performance measurements](PERFORMANCE.md)

## Develop and package

```sh
npm test
ASCIIFY_UNIVERSAL=1 npm run build
```

The tests cover Swift settings and display selection, plus JavaScript frame scheduling. The universal build targets Apple Silicon and Intel Macs on macOS 14 and later.

For distribution, build with `ASCIIFY_SIGN_IDENTITY` set to your Developer ID Application identity, notarize the app, and package the notarized bundle:

```sh
ditto -c -k --sequesterRsrc --keepParent \
  "build/ASCII Wallpaper Engine.app" "build/ASCII-Wallpaper-Engine-macOS.zip"
```

## Credits

**ayangabryl and the Asciify project** created the engine, the background gallery, and the procedural presets this app renders. ASCII Wallpaper Engine is an independent macOS integration. The native desktop host, display controls, and playback settings live in this repository. [Asciify background gallery](https://asciify.org/backgrounds) · [Asciify engine source](https://github.com/ayangabryl/asciify-engine)

The app pins `asciify-engine` 5.1.36 and applies a local build-time shader optimization for the thermal presets. The engine retains its upstream MIT license. [Engine license](LICENSES/asciify-engine.txt) · [Third-party notices](THIRD_PARTY.md)
