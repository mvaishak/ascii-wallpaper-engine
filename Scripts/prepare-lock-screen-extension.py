"""Adapt the pinned MIT-licensed Phosphene wallpaper extension for this app."""

from pathlib import Path
import sys


def replace(path: Path, old: str, new: str) -> None:
    source = path.read_text()
    if source.count(old) != 1:
        raise ValueError(f"{path.name} no longer matches the pinned extension")
    path.write_text(source.replace(old, new))


sources = Path(sys.argv[1])
for path in sources.glob("*.swift"):
    source = path.read_text()
    path.write_text(source.replace("glass.kagerou.phosphene", "local.asciify.wallpaper"))

replace(
    sources / "SettingsProvider.swift",
    r"Phosphene \u{2014} Video Wallpapers",
    "Mono",
)
replace(
    sources / "PhospheneExtension.swift",
    "            observeLibraryChanges()",
    "            observeLibraryChanges()\n            Task { @MainActor in SceneUpdates.watch() }",
)
replace(
    sources / "PhospheneExtension.swift",
    '                VideoLibrary.shared.scan()\n                extensionLog("[Extension] Library changed notification received, re-scanned")',
    "                SceneUpdates.refresh()\n                Task { @MainActor in SceneUpdates.watch() }",
)
replace(
    sources / "VideoDiscovery.swift",
    "func findVideoURL(forChoice videoID: String?) -> URL? {",
    "func findVideoURL(forChoice videoID: String?) -> URL? {\n    SceneUpdates.refresh()",
)
replace(
    sources / "WallpaperXPCHandler.swift",
    "    func update(withId _: Any?, request: Any?, reply: @escaping @Sendable ((any Error)?) -> Void) {",
    "    func update(withId _: Any?, request: Any?, reply: @escaping @Sendable ((any Error)?) -> Void) {\n"
    "        SceneUpdates.rememberSnapshotAgent(self)\n        SceneUpdates.refresh()\n"
    "        Task { @MainActor in SceneUpdates.watch() }",
)

replace(
    sources / "WallpaperXPCHandler.swift",
    "    func acquire(withId id: Any?, request: Any?, reply: @escaping @Sendable (Any?, (any Error)?) -> Void) {",
    "    func acquire(withId id: Any?, request: Any?, reply: @escaping @Sendable (Any?, (any Error)?) -> Void) {\n"
    "        SceneUpdates.rememberSnapshotAgent(self)",
)

# Keep Apple's code-signature check and reject callers if the identity check
# cannot complete on this OS.
validation = sources / "CallerValidation.swift"
source = validation.read_text()
if source.count("(fail-open)") != 3:
    raise ValueError("The pinned extension's caller validation has changed")
validation.write_text(source.replace("— accepting (fail-open)\")\n            return true", "— rejecting\")\n            return false"))
