# Amethyst iOS pull request review

## Open pull requests

Reviewed all 12 open upstream pull requests against `f98c4133` on December 5, 2026. The starting personal branch was `31b9908`. Commit links identify the reviewed revisions. The dispositions below describe integration recommendations for the personal repository.

### [#363 — Update development.yml](https://github.com/AngelAuraMC/Amethyst-iOS/pull/363)

**Request changes.** The release job has no dependency on the build, so artifact download can start before uploads finish. The shell passes `./release-assets/` and `*` as separate arguments to `gh release create`. A second push to the same branch would also try to create the same release tag. Require a successful build, select actual package files, and define tag and retry behavior before enabling publication.

EndOfTime6841 · [Reviewed commit beca518e](https://github.com/AngelAuraMC/Amethyst-iOS/commit/beca518e1c56ac045f056b016e6e976e2508003b)

### [#362 — Builtin StikJIT](https://github.com/AngelAuraMC/Amethyst-iOS/pull/362)

**Defer.** This proposal adds an embedded device-debugging helper and replaces both build workflows with a reusable workflow hard-coded to `runs-on: xcode-27`. A personal repository needs a matching runner for builds to start. The contributor reports testing on one iPad and one beta OS. The review covered build compatibility and package scope.

LxnChan · [Reviewed commit 64a76569](https://github.com/AngelAuraMC/Amethyst-iOS/commit/64a76569ea0457110aa3a9db7696be8a7dee6ed8)

### [#345 — Add Modrinth browsing and installed mod management](https://github.com/AngelAuraMC/Amethyst-iOS/pull/345)

**Request changes.** Concurrent project inspections can lose stored mod identity. `inspectWithVersions:` reads `index.plist` before asynchronous work and later writes its snapshot over the entire index. Another inspection or install can write additional entries in between, including CurseForge entries needed for offline identification. Serialize read–merge–write across all writers per profile and test overlapping inspections and installs. The author also reports that live CurseForge requests were untested. The standalone sidebar and account fix is available in #344.

vistaero · [Reviewed commit 8dd8cb2c](https://github.com/AngelAuraMC/Amethyst-iOS/commit/8dd8cb2cbccae0e678b98f3728484bd800bce633)

### [#344 — Fix launcher sidebar toggle and account presentation](https://github.com/AngelAuraMC/Amethyst-iOS/pull/344)

**Integrated.** The single commit removes a redundant sidebar toggle on column-style split views, measures the two-line account title and renders the skin head with a request identity check for recycled cells. The change merges cleanly into upstream main. The contributor reports iPhone and iPad simulator coverage and a physical iPad run. The personal repository also passed the sidebar, account and skin tests on a hosted iPad simulator. [Simulator check](https://github.com/maplehe8/iosipacompile/actions/runs/47622241057/job/145995789633)

vistaero · [Reviewed commit 6b68baec](https://github.com/AngelAuraMC/Amethyst-iOS/commit/6b68baecf402984b6cb914cc6a346c87f935d1d3)

### [#343 — Amethyst/gl4es116 build and gates](https://github.com/AngelAuraMC/Amethyst-iOS/pull/343)

**Request changes.** The renderer build copies its newly compiled dylib into the shared `Natives/resources/Frameworks` source tree, so simultaneous builds with different SDKs or platforms can overwrite one another’s inputs. The committed VS Code configuration also forces CMake to use a developer-specific absolute Windows path. Stage the library directly under each build output, remove the machine-specific setting, and exercise both renderer choices on supported devices.

Mobimi · [Reviewed commit 0e560dfb](https://github.com/AngelAuraMC/Amethyst-iOS/commit/0e560dfb656ab496d2568a220b568518dde8a624)

### [#340 — Create iOS, Java launcher](https://github.com/AngelAuraMC/Amethyst-iOS/pull/340)

**Skip.** The sole new file, `JavaApp/iOS, Java launcher`, contains one newline. It declares no Java code and is outside the Java source discovery path. There is no change in launcher behavior.

kdcs819-boop · [Reviewed commit bc4275c1](https://github.com/AngelAuraMC/Amethyst-iOS/commit/bc4275c11ff981816d92650632ede791e6b0aa38)

### [#315 — Update entitlements.sideload.xml](https://github.com/AngelAuraMC/Amethyst-iOS/pull/315)

**Skip.** The diff indents one XML key. Parsing the old and new entitlements yields identical keys, order and values. There is no signing or runtime change.

Ynnyny · [Reviewed commit af69fb41](https://github.com/AngelAuraMC/Amethyst-iOS/commit/af69fb41ea30736b6f9d58b18324d78c420403e3)

### [#293 — feat: LWJGL 3.4.1 + Java 25 support for Minecraft 26.x (revives #245)](https://github.com/AngelAuraMC/Amethyst-iOS/pull/293)

**Request changes.** Git reports a content conflict in `Natives/JavaLauncher.m`. The launcher also copies `cloudfix.zip` and enables it in `options.txt` on every game launch, including unaffected versions and renderers. A player who disabled the pack has it restored on the next launch, and an existing pack with that filename can be overwritten. Gate the workaround on version and renderer and preserve user choices. The author reports successful 26.1.2 play on one configuration. Later testers report corruption and lag with 26.2. Keep the original Taylen-chud and ryanmurf commits if the compatibility work is adopted.

ryanmurf · [Reviewed commit 67f7537f](https://github.com/AngelAuraMC/Amethyst-iOS/commit/67f7537f892a4966df3fb289e68f0bac461dbdec)

### [#227 — Feat/update mobileglues 1.3.4](https://github.com/AngelAuraMC/Amethyst-iOS/pull/227)

**Already in the personal repository.** The destination already contains the complete PR head, including the MobileGlues 1.3.4 submodule and updated CMake source path. The submitted workflow used `com.thenullastris.zenithlauncher` upload globs for Amethyst packages. Later commits in the personal repository revised artifact handling. Retain the destination workflow fixes.

thenullastris · [Reviewed commit faa625b5](https://github.com/AngelAuraMC/Amethyst-iOS/commit/faa625b5a2c1c74bf58818f7179f7ed102c9a4d4)

### [#223 — Revise AltStore/SideStore availability details](https://github.com/AngelAuraMC/Amethyst-iOS/pull/223)

**Documentation corrected.** The personal README now points to the upstream installation guide. The upstream installation guide provides an Amethyst AltSource for SideStore. The PR claims both apps list trusted sources for both nightly and release builds, without identifying those listings or separating the build channels. Link readers to the maintained installation guide for upstream builds and distinguish the fork’s own artifacts. [Upstream installation guide](https://wiki.angelauramc.dev/wiki/getting_started/INSTALL#ios).

Battleboy96 · [Reviewed commit 7933f5f0](https://github.com/AngelAuraMC/Amethyst-iOS/commit/7933f5f09ae21c4321863d2507b83959dd058e88)

### [#26 — How to add increased Memory Limit](https://github.com/AngelAuraMC/Amethyst-iOS/pull/26)

**Use the existing wiki instructions.** The contributor proposes a README walkthrough for an increased memory limit. An upstream maintainer requested that this guidance live in the wiki, which now contains the procedure. Link to the maintained instructions to avoid duplicating a mutable nightly download and account-sign-in workflow in the fork. [Maintainer comment](https://github.com/AngelAuraMC/Amethyst-iOS/pull/26#issuecomment-3529968224) · [Installation guide](https://wiki.angelauramc.dev/wiki/getting_started/INSTALL#ios).

Maxpro131 · [Reviewed commit 4f436e2f](https://github.com/AngelAuraMC/Amethyst-iOS/commit/4f436e2f451d98330e6960d12c73c9ec9a6bbfd6)

### [#3 — New Crowdin updates](https://github.com/AngelAuraMC/Amethyst-iOS/pull/3)

**Request changes.** The merged tree drops the existing translation of `preference.title.custom_env` in Arabic, Persian, Filipino, French, Italian, Japanese and Brazilian Portuguese. The new Mongolian `Localizable.strings` is zero bytes and fails Apple’s `plutil -lint`. Preserve existing translations for keys still used by the app, omit the empty file and regenerate the Crowdin changes.

AngelAuraMC-Bot · [Reviewed commit 244058c3](https://github.com/AngelAuraMC/Amethyst-iOS/commit/244058c3b5bf387c2cc28179ab5ee153eddc6750)

## Closed upstream pull requests

The review covered the 33 closed requests against upstream `f98c4133`. GitHub records six merges. Git ancestry confirms all six reached main, including the request first merged into the renderer branch. The other 27 PR heads are outside main’s history. The table records what each patch changes and where its proposed fix stands.

| PR | Reviewed head | GitHub state | Finding |
| --- | --- | --- | --- |
| [#365](https://github.com/AngelAuraMC/Amethyst-iOS/pull/365) | `082f3714` | Closed | Adds a release-only Java 25 artifact fetch and a VS Code ignore rule. Its build depends on a named artifact in another repository. Main already has a Java 25 packaging path. Verify that path and artifact availability before adopting a second source. |
| [#357](https://github.com/AngelAuraMC/Amethyst-iOS/pull/357) | `f1ea9232` | Closed | Introduces a separate SDL3 input/display bridge and an LWJGL 3.4.3 bundle across 120 files. The legacy and SDL paths require separate game launches and input tests before integration. |
| [#339](https://github.com/AngelAuraMC/Amethyst-iOS/pull/339) | `df88f904` | Closed | Adds a Codemagic workflow. It ignores JDK installation failure, invokes the release build, and only lists artifact paths. A successful CI run would still need to establish that the IPA exists. |
| [#329](https://github.com/AngelAuraMC/Amethyst-iOS/pull/329) | `b521a896` | Closed | The 26.3 selection tests match the exact version, parent, or an ID suffix. It also replaces CI, native libraries and audio code. Custom IDs and later versions need independent verification. |
| [#327](https://github.com/AngelAuraMC/Amethyst-iOS/pull/327) | `a27fd456` | Closed | Returns YES for every pair of recognizers in JAR mode. The PRI and SEC buttons are UIControl actions, while surface dragging uses touch events. The change does not establish a fix for holding a button while dragging. |
| [#305](https://github.com/AngelAuraMC/Amethyst-iOS/pull/305) | `129c95dd` | Closed | Bundles a modpack importer, JVM options and CI work. Its legacy asset fix is relevant: main discards the virtual asset flag and passes the hashed asset root to older games. See the integration notes for the scoped fix. |
| [#301](https://github.com/AngelAuraMC/Amethyst-iOS/pull/301) | `3e4b35c8` | Closed | Combines the LWJGL/Java 25 work with a renderer submodule fork and a change to resource-pack settings. The original dependency proposals have separate open reviews in #293 and #227. |
| [#277](https://github.com/AngelAuraMC/Amethyst-iOS/pull/277) | `8216233d` | Closed | Includes runtime, audio and rendering work alongside hundreds of generated CMake files under Natives/build_ltw. Main already packages Java 25. Runtime/audio changes still require an independent build and device validation. |
| [#251](https://github.com/AngelAuraMC/Amethyst-iOS/pull/251) | `66befca8` | Closed | Changes platform capability detection to a hardware heuristic. The iOS 26/27 hardware matrix and supported OS behavior remain unverified. |
| [#250](https://github.com/AngelAuraMC/Amethyst-iOS/pull/250) | `fec5bef3` | Closed | Adds Natives/resources/default.json. The active default is generated by generateAndSaveDefaultControl in CustomControlsUtils.m, and main received a new built-in layout in f98c413. This file alone does not update the active layout. |
| [#245](https://github.com/AngelAuraMC/Amethyst-iOS/pull/245) | `04d191ee` | Closed | Adds a dual LWJGL path and selects it from library or game version. The author describes the patch as untested. Open #293 continues this proposal. |
| [#238](https://github.com/AngelAuraMC/Amethyst-iOS/pull/238) | `7efe6b0b` | Closed | Downloads Java 25 from a contributor release and stages it in the bundle. Main now defines AME_JRE25_DIR and a Java 25 packaging step. A separate contributor download is unnecessary for that purpose. |
| [#237](https://github.com/AngelAuraMC/Amethyst-iOS/pull/237) | `9f6ee94e` | Closed | Replaces the logged allocation with a constant 960. The calculated allocation and validation are unchanged, so the change would conceal the configured value and leave the reported crash unresolved. |
| [#235](https://github.com/AngelAuraMC/Amethyst-iOS/pull/235) | `fb351663` | Closed | The entire README diff inserts a space on a blank line. The advertised badge is absent. |
| [#221](https://github.com/AngelAuraMC/Amethyst-iOS/pull/221) | `941dfbcb` | Closed | Replaces only the prebuilt MoltenVK library. The blob differs from those in #216 and #218. There is no source pin or build recipe in this patch to establish which binary to ship. |
| [#220](https://github.com/AngelAuraMC/Amethyst-iOS/pull/220) | `3354e626` | Closed | Adds iOS 26 loader workarounds. No device evidence here establishes a general fix for reports of a black screen. |
| [#218](https://github.com/AngelAuraMC/Amethyst-iOS/pull/218) | `0245655a` | Closed | Changes the development workflow, Java launcher and eleven native libraries together. The MoltenVK blob differs from #216 and #221. A renderer regression would be difficult to isolate across the bundled changes. |
| [#216](https://github.com/AngelAuraMC/Amethyst-iOS/pull/216) | `2de3f66f` | Closed | Adds an OpenAL stub JAR as well as a replacement MoltenVK binary. The two changes need separate compatibility checks for the Java classpath and renderer. |
| [#213](https://github.com/AngelAuraMC/Amethyst-iOS/pull/213) | `91cea8a3` | Closed | Adds an OpenAL stub JAR. MoltenVK is byte-identical to main, so this PR cannot deliver its advertised renderer update. |
| [#207](https://github.com/AngelAuraMC/Amethyst-iOS/pull/207) | `04e3b0db` | Closed | Adds a mod-specific touch transport, input UI and build changes. It requires a cooperating mod, with device tests for ordinary touch and the new input path before integration. |
| [#186](https://github.com/AngelAuraMC/Amethyst-iOS/pull/186) | `d40dcb13` | Closed | Has the same diff as #185. The proposed GLFW input defaults address a real null-unboxing path on a new window. The full upgrade also replaces the Java and native libraries. |
| [#185](https://github.com/AngelAuraMC/Amethyst-iOS/pull/185) | `f5cdc3fd` | Closed | Identical to #186 at the patch level. The LWJGL upgrade includes Java modules, native binaries and patched GLFW APIs, which must be tested as a compatible set. |
| [#118](https://github.com/AngelAuraMC/Amethyst-iOS/pull/118) | `5d0f7fca` | Closed | Only the English ANGLE tooltip changes, narrowing the upper bound to 1.21.5. The current tooltip still says 1.17+; an upper bound should be confirmed by a renderer/game test before advertising it. |
| [#81](https://github.com/AngelAuraMC/Amethyst-iOS/pull/81) | `13074949` | Merged | Merged and reachable. The Forge installer dismisses an active search controller before presenting the JVM screen. |
| [#78](https://github.com/AngelAuraMC/Amethyst-iOS/pull/78) | `faebb3d2` | Closed | Targets the former amethyst-actions-fixes branch. Its additional workflow publishes the entire repository to GitHub Pages. It does not repair the app build. |
| [#62](https://github.com/AngelAuraMC/Amethyst-iOS/pull/62) | `47e97dc4` | Merged | Merged and reachable. ForgeInstallViewController contains the installer version grouping, version search and UI revisions. |
| [#47](https://github.com/AngelAuraMC/Amethyst-iOS/pull/47) | `259e2654` | Merged | Merged and reachable. NeoForge metadata/installer URL changes and version formatting are in the installer history. |
| [#45](https://github.com/AngelAuraMC/Amethyst-iOS/pull/45) | `17176320` | Merged | Merged into renderer/mobileglues. That merge and the PR head are both reachable from main, which subsequently integrated the renderer branch. |
| [#41](https://github.com/AngelAuraMC/Amethyst-iOS/pull/41) | `40800e18` | Closed | Comments out the iOS 26 warning/exit. Main independently re-enabled iOS 26 support in 1717632 and subsequently revised compatibility handling. |
| [#18](https://github.com/AngelAuraMC/Amethyst-iOS/pull/18) | `04f913bb` | Closed | Only the development runner and setup steps change. The actual diff contains no MobileGlues dependency update. |
| [#4](https://github.com/AngelAuraMC/Amethyst-iOS/pull/4) | `22d957e9` | Merged | Merged and reachable. This brings in the README links and in-app news-page correction. |
| [#2](https://github.com/AngelAuraMC/Amethyst-iOS/pull/2) | `aaa71b84` | Closed | Historical Crowdin batch affecting 50 locale files, closed without merging its head. Open #3 tracks a newer batch, so replaying this snapshot could overwrite later work. |
| [#1](https://github.com/AngelAuraMC/Amethyst-iOS/pull/1) | `eab71ef8` | Merged | Merged and reachable. The original build-runner change and macOS CPU-count handling are in the history. |

## Personal repository pull requests

The destination had zero open or closed pull requests at the time of review. [Personal repository pull requests](https://github.com/maplehe8/iosipacompile/pulls?q=is%3Apr)

## LWJGL compatibility by game version

The SPIRV-Cross fix adds the official LWJGL 3.3.3 Java module and builds a matching C API from the Khronos source already pinned by MobileGlues. The existing launcher ships a patched LWJGL 3.3.3 core. Bytecode inspection found five references in PR 293’s 3.4.1 SPIRV-Cross module that this core cannot resolve, including two JNI call signatures and a different native callback constructor. The 3.3.3 module resolves against the existing core. [Upstream PR 293](https://github.com/AngelAuraMC/Amethyst-iOS/pull/293) · [Official Java module](https://repo.maven.apache.org/maven2/org/lwjgl/lwjgl-spvc/3.3.3/) · [Pinned native source](https://github.com/KhronosGroup/SPIRV-Cross/tree/a0fba56c34a6700f1724bf9b751da5b488a3775c)

| Minecraft | Declared dependencies | Result |
| --- | --- | --- |
| [1.21.11](https://piston-meta.mojang.com/v1/packages/c31ecfe312733cd148b29153a67639c60c640b0f/1.21.11.json) | Java 21 and LWJGL 3.3.3 with GLFW | The SPIRV-Cross module is additive. No existing GLFW/core library was replaced. A physical-device launch remains unverified. |
| [26.1.2](https://piston-meta.mojang.com/v1/packages/2e24cd7bdce60b3877c9099e16bd1da74e5eb6b7/26.1.2.json) | Java 25 and LWJGL 3.4.1 with GLFW | The client has no direct SPIRV-Cross member references. Its input setup calls newer GLFW preedit/IME interfaces. PR 293 reports a playable MobileGlues run on an M1 iPad with its wider set of changes. |
| [26.2](https://piston-meta.mojang.com/v1/packages/014ad484f47f238930708435310d64482631a969/26.2.json) | Java 25, LWJGL 3.4.1 with GLFW, SPIRV-Cross, shaderc, Vulkan and VMA | All 15 direct SPIRV-Cross member references in the released client resolve in the added module. The fork now supplies the monitor-name and platform queries. New GLFW IME callbacks and renderer behavior still need validation. |
| [26.3](https://piston-meta.mojang.com/v1/packages/1b9e8c024b5f63994b6fe842d1adec0ea25bc264/26.3.json) | Java 25 and LWJGL 3.4.3 with SDL | The client directly references 37 absent SDL classes in PR 293’s 3.4.1 library set. The report in issue 355 specifically fails to load SDL and refers to SDLPlatform. Validating a port requires an iOS SDL3 library and window, input, presentation and lifecycle tests. |

The released client files were verified against Mojang’s manifest SHA-1 hashes. The acceptance check built the application’s merged LWJGL JAR and the pinned native C library on arm64 macOS, then used JDK 8 and 21 to parse a Khronos SPIR-V fixture, reflect resources and generate GLSL. This verifies the selected component on the host. The host also exercised the emulated platform query, display enumeration and monitor-name lookup. Native rendering and input on iOS still require a device run. [Original SPIRV-Cross report](https://github.com/AngelAuraMC/Amethyst-iOS/issues/261) · [SDL failure report](https://github.com/AngelAuraMC/Amethyst-iOS/issues/355)
