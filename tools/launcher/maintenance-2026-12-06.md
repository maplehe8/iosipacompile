This release was built from [`9df345e`](https://github.com/maplehe8/iosipacompile/commit/9df345ef9d70d21801c834f2681291b48e6690ef) after [PR #5](https://github.com/maplehe8/iosipacompile/pull/5) merged into `main`.

## Downloads

| Package | Included Java runtimes | Download |
| --- | --- | --- |
| Full IPA | 8, 17, 21 and 25 | [Full .ipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06/org.angelauramc.amethyst-1.0-ios.ipa) |
| Slimmed IPA | Install separately | [Slimmed .ipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06/org.angelauramc.amethyst.slimmed-1.0-ios.ipa) |
| Full TrollStore package | 8, 17, 21 and 25 | [Full .tipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06/org.angelauramc.amethyst-1.0-ios-trollstore.tipa) |
| Slimmed TrollStore package | Install separately | [Slimmed .tipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06/org.angelauramc.amethyst.slimmed-1.0-ios-trollstore.tipa) |

## What changed since the December 5 build

- **Java selection.** The picker distinguishes a bundled runtime from an import with the same directory name and marks the one the launcher will use. Selecting the internal runtime keeps the import installed. At launch, the resolver checks the Java major version, architecture, OS, JVM, launcher library and standard library. A broken import can fall back to a usable bundled installation. The picker caches the displayed selection until it changes.
- **Startup alerts.** Memory, missing-runtime and Java-library errors now appear on the restored launcher after a game or installer transition finishes. The low-memory warning uses MiB and waits for the News screen to appear. On the previous build, a UIKit test found the error on a separate window after the launcher became key.
- **Control layouts.** Cancelling an edit restores drawer orientation. Undo and Redo restore child sizes and positions. Deleting one control preserves identical siblings. Loading a new layout clears the previous selection and undo history. A save-and-reload check preserved the edits to all 23 buttons in the layout attached to [upstream #204](https://github.com/AngelAuraMC/Amethyst-iOS/issues/204).
- **Legacy Forge.** The game loader uses its declared Gson while the launcher keeps its own copy. The downloader resolves the replacement ASM library and retains Java artifacts that also list desktop native classifiers. On Java 8 the official Forge 1.6.4 and 1.7.10 profiles resolved their expected Gson, ASM, LaunchWrapper, LZMA, JInput and LWJGL classes. Forge 1.7.10 also parsed a mod descriptor. Full iOS gameplay remains unverified. [Upstream #302](https://github.com/AngelAuraMC/Amethyst-iOS/issues/302)
- **Packaging.** Each full or slimmed bundle is assembled before its resource manifest is generated. Previous slimmed archives listed 842 Java runtime resources that the ZIP omitted. Rerunning packaging now creates a fresh archive.

## How this build was verified

The [main build](https://github.com/maplehe8/iosipacompile/actions/runs/47677564391) built the four iOS packages and passed **43 launcher checks** on an iPad Air (M3) simulator running iOS 18.5. Release verification checked the build archive's SHA-256, every package's ZIP integrity and resource files, the Java payloads, executable code-page hashes, the selected entitlement profiles, the new Forge code and the bundled license notices. No physical-device installation was performed.

## Status of the reported crashes

- **[#1 — imported Java 25](https://github.com/maplehe8/iosipacompile/issues/1).** The original Hynis Actions artifact has expired. On an iPhone 12 mini simulator running iOS 26.5, the bundled Java 25.0.4 initialized with a 925 MiB maximum heap and loaded Minecraft 26.2's entry class. This covers the bundled recovery option. The original imported runtime remains unverified. [Simulator results](https://github.com/maplehe8/iosipacompile/actions/runs/47676768223)
- **[#3 — Java 17 startup on M2 iPad Pro](https://github.com/maplehe8/iosipacompile/issues/3).** The original report recorded a `SIGBUS` inside HotSpot under LiveContainer on iPadOS 26.6 beta 2. On the sixth-generation 12.9-inch iPad Pro simulator, the closest installed runtime was iOS 26.5. The simulator declined to launch the published device app. A separate invocation of the simulator-targeted JVM used a 3,325 MiB maximum heap and loaded Minecraft 1.20.4's entry class. Both the original release's Java 17.0.17 and the current Java 17.0.20 passed that check. The reported crash was not reproduced, and the full game session remains unverified. [Package launch attempt](https://github.com/maplehe8/iosipacompile/actions/runs/47674227311) · [Current JVM](https://github.com/maplehe8/iosipacompile/actions/runs/47676768223) · [Original JVM comparison](https://github.com/maplehe8/iosipacompile/actions/runs/47677152625)

## Attribution

This personal distribution preserves the Git history and license of [AngelAuraMC/Amethyst-iOS](https://github.com/AngelAuraMC/Amethyst-iOS) and its [PojavLauncher iOS](https://github.com/PojavLauncherTeam/PojavLauncher_iOS) ancestry. All four packages carry the contributor credits and third-party notices. [Source and credits](https://github.com/maplehe8/iosipacompile/blob/9df345ef9d70d21801c834f2681291b48e6690ef/README.md)

