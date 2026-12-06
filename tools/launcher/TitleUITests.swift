import XCTest
import Vision

final class TitleUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: titleBundleID)
    private var selectedVersion = false
    private var pressedPlay = false

    private func screen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func finish(_ outcome: String, _ detail: String) {
        screen("02-outcome")
        let record: [String: Any] = [
            "outcome": outcome, "detail": detail, "version": titleVersion,
            "versionConfirmedInProfile": selectedVersion, "pressedPlay": pressedPlay,
            "gameTitleVerified": outcome == "game_title"
        ]
        let data = try! JSONSerialization.data(withJSONObject: record, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "title-outcome.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func profileRow() -> XCUIElement {
        return app.cells.containing(.staticText, identifier: "(Default)").firstMatch
    }

    private func openProfiles() -> Bool {
        if profileRow().waitForExistence(timeout: 3) { return true }
        var profiles = app.cells.containing(.staticText, identifier: "Profiles").firstMatch
        if !profiles.isHittable {
            let sidebar = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
            if sidebar.exists && sidebar.isHittable { sidebar.tap() }
            profiles = app.cells.containing(.staticText, identifier: "Profiles").firstMatch
        }
        if profiles.exists && profiles.isHittable { profiles.tap() }
        return profileRow().waitForExistence(timeout: 5)
    }

    private func selectVersion() -> String? {
        guard openProfiles() else { return "The Profiles table was unavailable." }
        let row = profileRow()
        if row.staticTexts[titleVersion].exists { selectedVersion = true; return nil }
        row.tap()
        let editor = app.navigationBars["Edit profile"]
        guard editor.waitForExistence(timeout: 5) else { return "The selected profile editor did not open." }
        let field = app.cells.containing(.staticText, identifier: "Version").textFields.firstMatch
        guard field.exists && field.isHittable else { return "The profile's Version field was unavailable." }
        field.tap()
        let releases = app.buttons["Releases"]
        guard releases.waitForExistence(timeout: 4) else { return "The release picker was unavailable." }
        releases.tap()
        let wheel = app.pickerWheels.firstMatch
        guard wheel.waitForExistence(timeout: 6), let value = wheel.value as? String, !value.isEmpty
        else { return "The picker did not receive the release list." }
        wheel.adjust(toPickerWheelValue: titleVersion)
        guard wheel.value as? String == titleVersion else { return "The requested release could not be selected." }
        let done = editor.buttons["Done"]
        guard done.exists && done.isHittable else { return "The profile Save action was unavailable." }
        done.tap()
        let saved = profileRow()
        selectedVersion = saved.waitForExistence(timeout: 5) && saved.staticTexts[titleVersion].exists
        return selectedVersion ? nil : "The saved profile did not show the requested release."
    }

    // Java draws the title menu into a surface outside UIKit's accessibility tree.
    // Require independent menu buttons in the same screenshot before calling it a title.
    private func hasGameMenu() -> Bool {
        guard let bitmap = XCUIScreen.main.screenshot().image.cgImage else { return false }
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(cgImage: bitmap).perform([request])) != nil else { return false }
        let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased() }
        func sees(_ text: String) -> Bool { words.contains { $0.contains(text) } }
        let main = sees("singleplayer") || sees("play demo world")
        let second = sees("multiplayer") || sees("reset demo world")
        return main && second && (sees("options") || sees("quit game") || sees("realms"))
    }

    func testFreshLauncherTitleAttempt() {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        guard app.wait(for: .runningForeground, timeout: 10) else {
            screen("01-initial"); finish("app_not_foreground", "The installed production application did not enter the foreground."); return
        }

        let possibleWarning = app.alerts.firstMatch
        if possibleWarning.exists && possibleWarning.label.lowercased().contains("limited amount of memory") {
            let ok = possibleWarning.buttons["OK"]
            if ok.exists { ok.tap() }
        }
        let versionProblem = selectVersion()
        screen("01-before-play")
        if let problem = versionProblem {
            finish("profile_unavailable", problem)
            return
        }

        let play = app.buttons["Play"]
        guard play.waitForExistence(timeout: 6), play.isEnabled && play.isHittable else {
            finish("play_unavailable", "The saved profile was visible, but Play was unavailable."); return
        }
        pressedPlay = true
        play.tap()

        let deadline = Date().addingTimeInterval(titleSeconds)
        repeat {
            if app.state != .runningForeground {
                finish("app_left_foreground", "The app left the foreground after Play."); return
            }
            let addAccount = app.cells.containing(.staticText, identifier: "Add account").firstMatch
            if addAccount.exists && addAccount.isHittable {
                addAccount.tap()
                let microsoft = app.buttons["Microsoft account"]
                if microsoft.waitForExistence(timeout: 4) {
                    finish("authentication_required", "Play opened the account picker. Microsoft sign-in is required to install the game on a fresh simulator. No sign-in was attempted."); return
                }
                finish("account_picker", "Play opened the account picker. No account was selected."); return
            }
            if app.buttons["Microsoft account"].isHittable {
                finish("authentication_required", "The Microsoft account option is visible. No sign-in was attempted."); return
            }
            if app.alerts.firstMatch.exists {
                finish("launcher_alert", "The launcher presented an alert. Its contents are in the outcome screenshot."); return
            }
            if !play.isHittable && !app.buttons["Details"].isHittable && hasGameMenu() {
                finish("game_title", "Three independent title-menu controls were recognized together on the rendered surface."); return
            }
            Thread.sleep(forTimeInterval: 1)
        } while Date() < deadline
        finish("no_title_before_timeout", "The title menu was not recognized before the observation period expired.")
    }
}
