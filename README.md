# I need to build and test a Kotlin Multiplatform iOS app from Windows without owning a Mac. What are my best options?

Write your shared Kotlin logic, Compose Multiplatform UI, and Android app on Windows, and run iOS simulator tests, simulator screenshots, and iOS builds free on GitHub Actions' `xcode-27` Apple silicon runners (for public repositories). Once you add Apple Developer signing secrets, the same workflow archives with Xcode 27.0 and uploads to TestFlight without needing a Mac on your desk.

<img src="docs/simulator.png" width="230" alt="This template's Kotlin Multiplatform Compose app in the iPhone simulator, built and photographed on a Mac mini M6 with ci/simulator.sh">

We're [Roomier](https://roomier.dev/mac/kotlin-multiplatform-ios-without-a-mac), and we rent out Macs. If you need to tap through your app instead of reading CI screenshots, you can run it in the iPhone simulator of a rented Mac mini M6, with its desktop in your browser on Windows. Xcode 27.3 and the iPhone simulator are on it, and nobody asks for your ID. It's [US$15 a day](https://roomier.dev/mac/order?for=day&from=github), US$59 a week or US$139 a month. [What it's good for](#when-you-need-to-tap-the-app-yourself-and-look-for-a-fault)

## What works on Windows by itself, and what doesn't

Per JetBrains' [Kotlin/Native target and host table](https://kotlinlang.org/docs/native-target-support.html) and [Kotlin Multiplatform FAQ](https://kotlinlang.org/docs/multiplatform/faq.html), Apple restricts `xcodebuild`, the iOS SDK, and the iOS simulator to macOS. Starting with **Kotlin 2.5.0**, JetBrains also [dropped Intel macOS (`x86_64`) as a Kotlin/Native host](https://kotlinlang.org/docs/whatsnew25.html), so building Apple targets now requires an Apple silicon Mac.

| Task | On Windows locally | On GitHub Actions (`xcode-27`) |
| --- | --- | --- |
| Write shared Kotlin (`commonMain`) and Compose Multiplatform UI | Yes | Yes |
| Run shared unit tests on JVM (`.\gradlew.bat :shared:jvmTest`) | Yes | Yes |
| Build and run the Android app (`.\gradlew.bat :androidApp:assembleDebug`) | Yes | Yes |
| Run shared unit tests inside an iPhone simulator (`:shared:iosSimulatorArm64Test`) | No | Yes |
| Link final iOS binaries (`iosArm64`, `iosSimulatorArm64`) or `cinterop`/CocoaPods | No | Yes |
| Launch the iOS app, take a simulator screenshot, or archive an `.ipa` | No | Yes |

When you run Gradle on Windows, Kotlin prints `The following Kotlin/Native targets cannot be built on this machine and are disabled: iosArm64, iosSimulatorArm64`. That warning is expected locally. You can pass `-Pkotlin.native.ignoreDisabledTargets=true` in PowerShell (for example, `.\gradlew.bat :shared:jvmTest -Pkotlin.native.ignoreDisabledTargets=true`) while editing shared or Android code, but keep it out of committed `gradle.properties` so Linux CI jobs never silently skip iOS tasks.

## Three steps to run it

1. **Create your repo (or copy the CI folder).** Click **Use this template** to start a new public repository from this working Kotlin 2.5.0 + Compose Multiplatform 1.13.0 app. Already have a KMP project on Windows? Copy `.github/workflows/ios.yml`, `ci/`, and `.gitattributes` into your repo root, check `CI_SHARED_MODULE` and `CI_SCHEME` at the top of `ios.yml`, and mark the scripts executable in Git (works in PowerShell, Git Bash, Linux, and macOS):

```sh
git add --chmod=+x ci/*.sh gradlew
```

2. **Edit your shared code and bundle ID.** Put shared logic and Compose Multiplatform screens in `shared/src/commonMain/`, write shared tests in `shared/src/commonTest/`, and test locally on Windows PowerShell with `.\gradlew.bat :shared:jvmTest` or `.\gradlew.bat :androidApp:assembleDebug`. Before signing for TestFlight, set your own reverse-domain `BUNDLE_ID` in `iosApp/Configuration/Config.xcconfig`.
3. **Push to `main` and open the Actions tab.** GitHub's `xcode-27` runner selects finished Xcode 27.0 (matching Kotlin 2.5.0's compatibility table), runs `:shared:iosSimulatorArm64Test` inside an iOS 27.0 iPhone simulator, compiles and launches `iosApp`, captures a screenshot, and packages an unsigned Release device `.ipa` with no Apple account required.

## What comes out

Every push to `main` and pull request uploads three artifacts with no Apple account or secrets:

| Artifact | Path inside artifact | Needs Apple account? | What it proves |
| --- | --- | --- | --- |
| `ios-test-reports` | `index.html` and XML test results | No | Your `commonTest` suite compiled with Kotlin/Native and passed natively inside an iPhone simulator. |
| `simulator-screenshot` | `simulator.png` | No | `embedAndSignAppleFrameworkForXcode` linked `Shared.framework`, `iosApp` compiled against the iOS 27.0 SDK, launched on the simulator, and rendered Compose Multiplatform past the launch screen. |
| `unsigned-ipa` | `App-unsigned.ipa` | No | Full Release `iosArm64` Kotlin/Native and Xcode device build succeeded. Cannot be installed on a regular iPhone until signed. |
| `signed-ipa` (on `v*` tag or manual run) | `App.ipa`, `dSYMs.zip` | Yes (US$99/year) | Signed Release archive ready for TestFlight, plus debug symbols. |

### Optional: signing and TestFlight secrets from Windows (no Mac required)

When you are ready to install on a real iPhone through TestFlight, enroll in the [Apple Developer Program](https://developer.apple.com/programs/) (US$99 a year) and run these commands in **Git Bash or WSL** on Windows (not PowerShell, since `openssl`, `base64`, and `<` input redirection come from Git Bash) or any Linux terminal. Without these secrets, pushing a `v*` tag or running the workflow manually with signing enabled fails in a few seconds on `ubuntu-slim` and prints the missing secret names.

**1. Distribution certificate (`CERTIFICATE_P12`, `CERTIFICATE_PASSWORD`).** Create a key and CSR (`MSYS_NO_PATHCONV=1` stops Git Bash from rewriting `-subj`):

```sh
MSYS_NO_PATHCONV=1 openssl req -new -newkey rsa:2048 -nodes \
  -keyout app.key -out app.csr \
  -subj "/emailAddress=you@example.com/CN=Your Name/C=US"
```

Upload `app.csr` at [Apple Certificates](https://developer.apple.com/account/resources/certificates/add), choose **Apple Distribution**, download `distribution.cer`, and export the `.p12`:

```sh
openssl x509 -inform der -in distribution.cer -out distribution.pem
openssl pkcs12 -export -legacy -inkey app.key -in distribution.pem -out certificate.p12
base64 < certificate.p12 | gh secret set CERTIFICATE_P12
gh secret set CERTIFICATE_PASSWORD
```

Keep `-legacy` on OpenSSL 3 (including Windows Git Bash) so macOS `security import` can open the `.p12`. Never commit `app.key`.

**2. Provisioning profile (`PROVISIONING_PROFILE`).** Register your `BUNDLE_ID` under [Identifiers](https://developer.apple.com/account/resources/identifiers/add/bundleId), create an **App Store Connect** profile under [Profiles](https://developer.apple.com/account/resources/profiles/add), download `profile.mobileprovision`, and store it:

```sh
base64 < profile.mobileprovision | gh secret set PROVISIONING_PROFILE
```

**3. App Store Connect API key (`APP_STORE_KEY`, `APP_STORE_KEY_ID`, `APP_STORE_ISSUER_ID`).** Create the app record in [App Store Connect](https://appstoreconnect.apple.com/apps), then create a team key with the **App Manager** role under [App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api). Download the `.p8` file once and store the raw PEM text (not base64):

```sh
gh secret set APP_STORE_KEY < AuthKey_XXXXXXXXXX.p8
gh secret set APP_STORE_KEY_ID
gh secret set APP_STORE_ISSUER_ID
```

Open **Actions -> iOS -> Run workflow**, check **Upload the signed .ipa to TestFlight**, and run it (or push a tag like `v1.0.0`).

## What goes wrong and why

| What goes wrong | Why it happens and how this template handles it | Source |
| --- | --- | --- |
| `The following Kotlin/Native targets cannot be built on this machine and are disabled` | Windows and Linux cannot link final Apple binaries or run iOS simulator tests. Keep `iosSimulatorArm64Test` and `xcodebuild` on an Apple silicon Mac runner, and never commit `kotlin.native.ignoreDisabledTargets=true` if Linux CI runs your Gradle tasks. | [Kotlin/Native target support](https://kotlinlang.org/docs/native-target-support.html) |
| `./gradlew: /bin/sh^M: bad interpreter` or `Permission denied` on macOS CI | Git on Windows with `core.autocrlf=true` checks in CRLF line endings or drops the `+x` mode bit. `.gitattributes` forces LF on `gradlew` and `ci/*.sh`, and `ci/common.sh` runs `chmod +x ./gradlew` if needed. | [Git attributes docs](https://git-scm.com/docs/gitattributes) |
| `Sandbox: bash(...) deny(1) file-write-create` during Xcode build | Xcode's user script sandboxing blocks the `Compile Kotlin Framework` build phase from running `./gradlew :shared:embedAndSignAppleFrameworkForXcode`. `project.pbxproj` sets `ENABLE_USER_SCRIPT_SANDBOXING = NO;`. | [Kotlin Multiplatform Xcode setup](https://kotlinlang.org/docs/multiplatform/multiplatform-integrate-in-existing-app.html) |
| Kotlin 2.5.0 fails on an Intel Mac runner (`macos-26-intel`) | Kotlin 2.5.0 dropped `x86_64` macOS as a Kotlin/Native host. Run iOS jobs on Apple silicon (`xcode-27`). | [What's new in Kotlin 2.5.0](https://kotlinlang.org/docs/whatsnew25.html) |
| `iosSimulatorArm64Test` fails to find a simulator or rejects `deviceId` | Kotlin 2.5.0 deprecated `deviceId` to an error in favor of `--device`. `ci/test-ios.sh` reads available iPhones matching the active Xcode's simulator SDK from `xcrun simctl list devices available` and passes `--device="$phone"`. | [`KotlinNativeTest.kt` (Kotlin 2.5.0)](https://github.com/JetBrains/kotlin/blob/v2.5.0/libraries/tools/kotlin-gradle-plugin/src/common/kotlin/org/jetbrains/kotlin/gradle/targets/native/tasks/KotlinNativeTest.kt) |
| `Unable to locate a Java Runtime` after `brew install openjdk@21` on a Mac without `sudo` | Homebrew's `openjdk@21` is keg-only, so macOS's `/usr/bin/java` stub won't find it unless `JAVA_HOME` is set. Export `JAVA_HOME="$(brew --prefix openjdk@21)/libexec/openjdk.jdk/Contents/Home"` in your shell; `project.pbxproj` also falls back to Homebrew's JDK paths when you build from Xcode. | [Homebrew `openjdk@21`](https://formulae.brew.sh/formula/openjdk@21) |
| Compose Multiplatform 1.13.0 fails Android compile with `compileSdk 37.1` error | Compose Multiplatform 1.13.0 raised `minSdk` to 24 and requires `compileSdk` 37.1. With AGP 9.4+, set `compileSdk { version = release(37) { minorApiLevel = 1 } }` inside `kotlin { android { ... } }`. | [Compose Multiplatform 1.13.0 release](https://github.com/JetBrains/compose-multiplatform/releases/tag/v1.13.0), [Android KMP plugin](https://developer.android.com/kotlin/multiplatform/plugin) |
| `Kotlin/KMP-App-Template` doesn't run iOS CI after you click "Use this template" | JetBrains' template gates `.github/workflows/build-ios.yml` to `Kotlin/KMP-App-Template` only and runs `template-cleanup.yml` to delete `.github/` on first push. | [`Kotlin/KMP-App-Template`](https://github.com/Kotlin/KMP-App-Template/blob/main/.github/workflows/template-cleanup.yml) |
| `security import` rejects a valid `.p12` password | OpenSSL 3+ defaults to ciphers macOS rejects with a misleading password error. Export with `openssl pkcs12 -export -legacy`. | [OpenSSL `pkcs12` manual](https://docs.openssl.org/3.0/man1/openssl-pkcs12/) |
| Keychain locks mid-build (300-second default timeout) | Cold Kotlin/Native + Compose builds easily pass 300 seconds before `codesign`. `ci/sign-in.sh` creates an isolated keychain with a 6-hour timeout (`-t 21600`) and installs profiles in Xcode 16+'s `UserData/Provisioning Profiles`. | [GitHub Xcode signing guide](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) |
| App Store Connect rejects uploads built with older Xcode | Starting April 2027, App Store Connect requires Xcode 27 and the iOS 27 SDK (minimum deployment target iOS 15+). This workflow targets `xcode-27` and sets `IPHONEOS_DEPLOYMENT_TARGET = 15.3`. | [Apple App Store submitting](https://developer.apple.com/app-store/submitting/) |

## What costs what (checked December 30, 2026)

Start with free CI if you only need automated simulator tests, screenshots, and TestFlight builds:

| Option | Free tier | Paid pricing | Notes for KMP on Windows |
| --- | --- | --- | --- |
| **GitHub Actions (this template)** | Free standard macOS runners (`xcode-27`) on public repositories | Private repos: US$0.062/min on standard macOS runners after monthly included compute allowance (US$12 on Free, about 193 macOS min) | Standard runners are free on public repos; larger runners are billed on all repos ([billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), [runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)). |
| **Codemagic** | 250 free macOS M2 minutes/month for individuals (1 team member) | Pay-as-you-go US$0.095/min (M2) or US$0.114/min (M4) | Supports custom YAML workflows and automatic iOS code signing ([pricing](https://codemagic.io/pricing/)). |
| **Apple Xcode Cloud** | 25 compute hours/month included with Apple Developer Program | 100 compute hours/month for US$49.99/month | Needs a Mac with Xcode once to set up the first workflow ([Xcode Cloud](https://developer.apple.com/xcode-cloud/)). |
| **Bitrise** | Free Hobby plan | Pay-as-you-go scaling, or Starter Tier 1 from US$89/month billed annually (US$99/month monthly) | Hosted macOS CI with mobile workflow steps ([pricing](https://bitrise.io/pricing)). |
| **Apple Developer Program** | None (not needed for simulator tests or unsigned builds) | US$99/year to Apple | Required for TestFlight and App Store distribution ([enroll](https://developer.apple.com/programs/)). |

## When you need to tap the app yourself and look for a fault

CI test logs and screenshots handle most pushes, but they get slow when you are chasing an iOS-only layout glitch, safe-area inset bug, `cinterop` crash, or first-time Xcode signing issue. At that point, a rented Apple silicon Mac you can open from Windows saves hours.

We're [Roomier](https://roomier.dev/mac/kotlin-multiplatform-ios-without-a-mac), and we rent out whole Mac mini M6 machines in Calgary (12 cores, 16 GB of memory, 245 GB of disk with 130 GB free, macOS 27, with Xcode 27.3, the iPhone simulator, Homebrew, Git, and Node.js preinstalled, no ID check, standard user by default or administrator rights if you say so when you order, same price, with less memory). For Kotlin Multiplatform, copy your repo over from Windows with `npx -y roomier bring` (or `git clone` over `npx -y roomier ssh`), then run this on the Mac (no `sudo` needed):

```sh
brew install openjdk@21
export JAVA_HOME="$(brew --prefix openjdk@21)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
ci/test-ios.sh
ci/simulator.sh
```

We ran these steps there on December 30, 2026, with this template and over SSH from another Mac: 11 seconds for the JDK, 1 min 57 s for the first test run in the simulator (Gradle, Kotlin/Native and Compose are downloaded in it), 34 seconds to build the app and open it, and 6 seconds for the tests a second time.

To tap through the simulator or inspect Signing & Capabilities interactively, open the Mac's desktop in your browser on Windows and run `open iosApp/iosApp.xcodeproj` (the `Compile Kotlin Framework` build phase automatically picks up Homebrew's `openjdk@21`). It's US$139 a month, US$59 a week, or [US$15 a day](https://roomier.dev/mac/order?for=day&from=github): a day or week ends on its own, and you can cancel a month any day and [only pay for the days you had it](https://roomier.dev/mac/order?for=month&from=github). If you only want a cheaper single M4 day and don't mind a government photo ID camera check, [Scaleway](https://www.scaleway.com/en/pricing/apple-silicon/) starts lower per day (EUR 5.28/day, rising to EUR 6/day on January 1, 2027); if you want `sudo` on the full 16 GB M6 with Xcode 27.3 preinstalled, [MacRun](https://macrun.dev/pricing) offers that at the same day/week rate (without prorated monthly refunds after day 3).

**This workflow on a Mac of your own:** it took 24 min 48 s on GitHub's standard Mac and 5 min 4 s on our Mac mini M6. After one changed line, it took 2 min 13 s there without its cache steps. One run each, without the wait for a Mac. [What was the same, and what wasn't](https://github.com/Meridian-15/ios-build-times/blob/main/whole-workflows/README.md). In a private repository, `npx -y roomier runner` connects a [rented M6](https://roomier.dev/mac/order?for=month&from=github), and `runs-on: roomier` sends the job there. In a public one, stay with GitHub's Macs: they're free.

## Pinned versions and what has not been tried yet

Every version below is pinned inside JetBrains' [Compatibility guide for Kotlin Multiplatform](https://kotlinlang.org/docs/multiplatform/multiplatform-compatibility-guide.html) and [Compose Multiplatform: Compatibility and versions](https://kotlinlang.org/docs/multiplatform/compose-compatibility-and-versioning.html) together (Kotlin 2.5.0 specifies Gradle `8.14` to `9.8.1`, AGP `8.8.2` to `9.4.1`, and Xcode `27.0`; Compose Multiplatform 1.13.0 pairs with Kotlin 2.5.0 and requires `compileSdk` 37.1, supported by AGP 9.4.1):

| Component | Version in this template | Checked December 30, 2026 |
| --- | --- | --- |
| Kotlin | `2.5.0` | [Kotlin 2.5.0 release](https://github.com/JetBrains/kotlin/releases/tag/v2.5.0) and [Kotlin Multiplatform compatibility guide](https://kotlinlang.org/docs/multiplatform/multiplatform-compatibility-guide.html) |
| Compose Multiplatform | `1.13.0` | [Compose Multiplatform 1.13.0 release](https://github.com/JetBrains/compose-multiplatform/releases/tag/v1.13.0) and [Compose compatibility and versions](https://kotlinlang.org/docs/multiplatform/compose-compatibility-and-versioning.html) |
| Gradle | `9.8.1` | Maximum fully supported Gradle in [Kotlin 2.5.0 compatibility table](https://kotlinlang.org/docs/gradle-configure-project.html) (AGP 9.4.1 requires Gradle >= 9.6.0) |
| Android Gradle Plugin | `9.4.1` | Maximum AGP in [Kotlin 2.5.0 compatibility table](https://kotlinlang.org/docs/multiplatform/multiplatform-compatibility-guide.html); supports `compileSdk` 37.1 |
| Xcode in CI (`xcode-27` runner) | `27.0` | Finished `/Applications/Xcode_27.app` (`27A266a`) with iOS 27.0 SDK and iOS 27.0 simulators on [GitHub `xcode-27` image](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md), matching Kotlin 2.5.0's compatibility table |
| GitHub Actions | `actions/checkout@v7`, `actions/setup-java@v6`, `gradle/actions/setup-gradle@v6`, `actions/upload-artifact@v7` | Latest stable major versions on GitHub |

**Status of checks:** On a Mac mini M6 (macOS 27.3.1, Xcode 27.3, standard user, December 30, 2026), `ci/test-ios.sh` and `ci/simulator.sh` both passed: the shared tests ran in an iPhone simulator and the Compose app opened there. JetBrains' compatibility table lists Xcode 27.0 for Kotlin 2.5.0, and Xcode 27.3 worked for this app. Offline script and project checks (`bash ci/selftest.sh`: shell syntax, XML/plist linting, Xcode selection, simulator selection, and signing/patcher logic) passed locally. On GitHub's own `xcode-27` Mac, [the whole workflow passed](https://github.com/Meridian-15/kotlin-multiplatform-ios-without-a-mac/actions/runs/52646942115) on December 30, 2026 (Kotlin 2.5.0, Compose Multiplatform 1.13.0, Gradle 9.8.1, AGP 9.4.1, Xcode 27.0): 8 minutes for the shared tests in the simulator, 9 for the screenshot, 7 for the unsigned `.ipa`, 25 in all, with nothing cached. Real Apple Developer signing and TestFlight upload (`sign` job) require a paid Apple Developer account and have not been run from this template.

```sh
bash ci/selftest.sh    # run in Git Bash, WSL, Linux, or macOS (checks scripts and Xcode plists offline)
```

---

Made by [Roomier](https://roomier.dev/mac/kotlin-multiplatform-ios-without-a-mac), Meridian 15 Ltd., Calgary, Canada. Questions or fixes: hello@roomier.dev.

[MIT License](LICENSE). Not affiliated with Apple, JetBrains, Google, or GitHub. Xcode, TestFlight, iPhone, and macOS are trademarks of Apple Inc. Kotlin is a trademark of the Kotlin Foundation. GitHub is a trademark of GitHub, Inc.
