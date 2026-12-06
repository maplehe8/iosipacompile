This revision signs and verifies the assembled Simulator app with Apple's standard ad hoc signature. The downloads below are for iOS devices. [Source commit](https://github.com/maplehe8/iosipacompile/commit/2b9129de4750230d1d0f614556eec32b5e8afee2) · [Changes since the previous release](https://github.com/maplehe8/iosipacompile/compare/maintenance-2026-12-06...2b9129de4750230d1d0f614556eec32b5e8afee2) · [Main build](https://github.com/maplehe8/iosipacompile/actions/runs/47705948084)

## Downloads

| Package | Included Java runtimes | Download |
| --- | --- | --- |
| Full IPA | 8, 17, 21 and 25 | [Full .ipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06.1/org.angelauramc.amethyst-1.0-ios.ipa) |
| Slimmed IPA | Install separately | [Slimmed .ipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06.1/org.angelauramc.amethyst.slimmed-1.0-ios.ipa) |
| Full TrollStore package | 8, 17, 21 and 25 | [Full .tipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06.1/org.angelauramc.amethyst-1.0-ios-trollstore.tipa) |
| Slimmed TrollStore package | Install separately | [Slimmed .tipa](https://github.com/maplehe8/iosipacompile/releases/download/maintenance-2026-12-06.1/org.angelauramc.amethyst.slimmed-1.0-ios-trollstore.tipa) |

## Packaging change

On macOS the build signs each completed iOS Simulator app immediately before archiving it and checks the signature with Apple’s `codesign`. The standard Simulator signature carries no root entitlements. Both the full and slimmed archives were extracted and their app signatures verified. [Pull request #6](https://github.com/maplehe8/iosipacompile/pull/6) · [Simulator archive checks](https://github.com/maplehe8/iosipacompile/actions/runs/47705365649)

## Simulator launch evidence

The comparison used Simulator packages built from the previous release source on iOS 26.5 (23F77). Before the signing change, both the iPhone 12 mini and sixth-generation 12.9-inch iPad Pro installed the app. Both crash reports recorded `SIGKILL (Code Signature Invalid)` before the launcher opened. [Simulator build](https://github.com/maplehe8/iosipacompile/actions/runs/47701842686) · [Baseline launch attempts](https://github.com/maplehe8/iosipacompile/actions/runs/47702144084)

- **iPhone 12 mini, Minecraft 26.2.** With the standard Simulator signature, the launcher opened. The UI test selected and saved a 26.2 profile, tapped Play and captured the Microsoft and local account choices. A second run using the packaged fix on iOS 18.5 also confirmed the saved 26.2 profile, pressed Play and stopped at account selection. [Packaged iPhone test](https://github.com/maplehe8/iosipacompile/actions/runs/47706143618/job/146261024613) · [iOS 26.5 test and screenshots](https://github.com/maplehe8/iosipacompile/actions/runs/47703203837/job/146251724970)
- **iPad Pro, Minecraft 1.20.4.** The first signed attempt on iPadOS 26.5 timed out. On iPadOS 18.5 the fixed package opened on the same iPad model. The test configured the default game profile, verified 1.20.4 on screen, pressed Play and reached account selection. It stopped before downloading or starting the game. The reported LiveContainer crash on iPadOS 26.6 beta 2 remains unverified. [26.5 launch](https://github.com/maplehe8/iosipacompile/actions/runs/47703203837/job/146251725288) · [18.5 profile and Play test](https://github.com/maplehe8/iosipacompile/actions/runs/47706143618/job/146261024201) · [Previous JVM comparison](https://github.com/maplehe8/iosipacompile/actions/runs/47677152625)

Neither Minecraft title screen was reached. The two issue reports remain open. [Imported Java 25 report](https://github.com/maplehe8/iosipacompile/issues/1) · [Java 17 iPad report](https://github.com/maplehe8/iosipacompile/issues/3)

The previous release notes cover Java selection, control layout saves, startup alerts, legacy Forge and package contents. [December 6 release notes](https://github.com/maplehe8/iosipacompile/releases/tag/maintenance-2026-12-06)

## Attribution

This personal distribution preserves the upstream Git history and license. The four device packages include contributor credits and third-party notices. [AngelAuraMC/Amethyst-iOS](https://github.com/AngelAuraMC/Amethyst-iOS) · [PojavLauncher iOS](https://github.com/PojavLauncherTeam/PojavLauncher_iOS) · [Source and credits for this revision](https://github.com/maplehe8/iosipacompile/blob/2b9129de4750230d1d0f614556eec32b5e8afee2/README.md)
