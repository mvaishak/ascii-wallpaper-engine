# Performance on the M4 MacBook Air

Cascade ran on the built-in display in both 60 FPS configurations. The benchmarks used the same palette, character set, pointer setting, and CPU fallback setting. Two runs per configuration each warmed up for four seconds and sampled for eight seconds. The table averages the two runs. Economy reduces the number of pixels rendered per frame from up to 1.2 million to 250,000.

| Configuration | CPU, % of one core | GPU time, % of elapsed time | Physical footprint, MiB |
| --- | ---: | ---: | ---: |
| Previous build, Efficient, 60 FPS | 0.66% | 5.26% | 159 |
| Updated build, Economy, 60 FPS | 0.65% | 3.88% | 148 |
| Previous build, started paused | <0.01% | 0% measured | 81.5 |
| Updated build, started paused | <0.01% | 0% measured | 54.1 |
| Empty WebKit wallpaper | <0.01% | 0% measured | 68.3 |
| App started with wallpaper off | <0.01% | 0% measured | 12.0 |

The paused comparison used Thermal Arcs at Efficient resolution. The paused and idle controls warmed up for six seconds and ran for ten seconds each. The empty case opened the same local WebKit surface with a stub in place of the Asciify renderer. The wallpaper-off case kept the native menu bar app running without a wallpaper surface.

CPU and physical footprint came from macOS process resource counters. GPU time came from the Apple GPU driver's cumulative per-process counters. The figures cover the app and its WebKit helpers. Foreground window coverage and the GPU's operating state can affect these short samples.

A 100× memory reduction from the previous 60 FPS result would require a footprint of about 1.6 MiB. The measured wallpaper-off control alone used 12 MiB, and the empty WebKit control used 68 MiB. These controls show the overhead of the current app and renderer architecture on this Mac. They establish an empirical baseline for this build, while a different rendering architecture would need its own measurement.

## Thermal Ribbons at 60 FPS, Retina

The comparison used the built-in display, the same Thermal Ribbons settings, and one Asciify instance at a time. The benchmark isolated Asciify's process group and sampled each configuration for roughly six seconds after startup.

| Configuration | Asciify CPU, % of one core | Asciify GPU time | WindowServer CPU, % of one core |
| --- | ---: | ---: | ---: |
| Previous Retina shader | 0.87% | 37.7% | 40.5% |
| Updated Retina shader | 0.83% | 18.9% | 40.1% |
| Wallpaper off, two samples | <0.01% | 0% measured | 37.8–40.8% |

The three thermal presets evaluate their smooth lighting field into a compact texture. The final composition, glyphs, and film grain still use the Retina backing size. The optimized grain uses a different sequence of noise with the same triangular distribution. A WebKit check confirmed a 1400 × 880 backing at 2× with 90 animation callbacks in 1.5 seconds.

In eight native AppKit popup trials per build, the median time from calling AppKit to seeing the menu window ordered by WindowServer was about 34 ms before the shader changes and 33 ms after. This measures the popup path after the call reaches AppKit. It leaves physical click routing and final screen presentation outside the measured interval.

## Physical menu interaction

The live trace kept the standard AppKit menu and Thermal Ribbons at 60 FPS and Retina. A temporary diagnostic build logged mouse-event timestamps, AppKit's menu and highlight callbacks, and when WindowServer listed the menu as on screen.

| Timing | Samples | Median | Range |
| --- | ---: | ---: | ---: |
| Physical mouse-down to AppKit menu callback | 6 | 25.4 ms | 16.9–40.6 ms |
| AppKit menu callback to WindowServer ordering the menu | 6 | 31.0 ms | 17.1–43.6 ms |
| Physical mouse-down to menu window ordered | 6 | 55.6 ms | 34.0–84.2 ms |
| Mouse movement to AppKit row-highlight callback | 138 | 11.9 ms | 4.0–23.2 ms |

The hover interval ends in AppKit. The window-order interval ends when the menu is listed as on screen. Neither measures when the final pixels appeared on the panel. A separate menu-area frame probe ended without a second interaction sample.

In the live profiler capture, 2,361 of 3,282 WindowServer samples included SkyLight display updates, and 1,457 included Metal layer compositing. These stack categories overlap. Core Animation stacks included binding and updating display surfaces. AppKit's timely highlight callbacks show that the measured row selection work was prompt. The trace did not establish where any later visual delay took place.

In an eight-second GPU-client sample with Asciify running, WindowServer used 43.7% of one CPU core and accounted for GPU time equivalent to 52.3% of elapsed time. With Asciify quit, WindowServer used 41.1% of one core and accounted for 23.7% GPU time. After restoring Asciify, WindowServer measured 41.4% of one core and 22.5% GPU time. The original GPU peak did not repeat. The off profiler still showed the same dominant display-update and Metal compositing paths. The short samples show persistent compositor CPU load with Asciify off. The stacks alone do not attribute the remaining work to individual apps.

## Paired display capture at 60 FPS Retina

The paired test used the Zine preset on the built-in display and the standard AppKit status menu. A cropped ScreenCaptureKit stream recorded display timestamps and color averages from a strip inside the menu. The two passes used the same instrumentation. No screenshot or video was saved. The first attempt used Standard resolution and was excluded from the Retina comparison.

| Measurement | Wallpaper playing | Wallpaper off |
| --- | ---: | ---: |
| Mouse movement to AppKit highlight callback, median | 11.3 ms (38 events) | 11.0 ms (18 events) |
| Mouse movement to half of the visible highlight color change, median | 27.7 ms (20 matched changes) | 43.1 ms (3 matched changes) |
| WindowServer CPU, average of bins inside menu tracking | 46.2% of one core (4 bins) | 44.3% (1 bin) |
| WindowServer GPU time as a share of elapsed time | 73.2% (4 bins) | 38.7% (1 bin) |

The user reported that scrolling through the rows felt slower with the wallpaper playing. Tagged hover changes with enough separation and a measurable color change entered the visual estimate. The off pass yielded too few matches to compare visible latency reliably. The short GPU comparison shows higher compositor load during the playing pass and does not establish when that load caused a visible hitch. Playback was restored to 60 FPS Retina with the production build.
