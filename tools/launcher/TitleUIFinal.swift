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

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        return app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    private func confirmProfile() -> String? {
        let row = profileRow()
        if !row.waitForExistence(timeout: 5) {
            let profiles = app.cells.containing(.staticText, identifier: "Profiles").firstMatch
            if !profiles.isHittable {
                let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
                if toggle.exists && toggle.isHittable { toggle.tap() }
            }
            if profiles.exists && profiles.isHittable { profiles.tap() }
        }
        guard row.waitForExistence(timeout: 6) else { return "The default profile row was unavailable." }
        let version = row.staticTexts[titleVersion]
        let play = app.buttons["Play"]
        // In portrait the primary column can overlay the detail table while its
        // rows still exist in accessibility. Tapping the empty detail background
        // dismisses the overlay without selecting another instance or profile.
        if !version.isHittable || !play.isHittable {
            point(0.94, 0.67).tap()
        }
        guard version.waitForExistence(timeout: 5), play.waitForExistence(timeout: 5) else {
            return "The requested version was not displayed in the default profile."
        }
        let deadline = Date().addingTimeInterval(5)
        repeat {
            if version.isHittable && play.isHittable {
                selectedVersion = true
                return nil
            }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date() < deadline
        // Some UITableViewCell subtitle labels have no independent accessibility
        // hit point. Accept them only when OCR sees the version on the rendered page.
        let text = screenText()
        if text.contains(titleVersion) && text.contains("play") && play.isEnabled {
            selectedVersion = true
            return nil
        }
        return "The selected version and Play could not both be confirmed on screen."
    }

    private func screenText() -> [String] {
        guard let bitmap = XCUIScreen.main.screenshot().image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(cgImage: bitmap).perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased() }
    }

    // Java draws the title menu into a surface outside UIKit's accessibility tree.
    // Require independent menu buttons in the same screenshot before calling it a title.
    private func hasGameMenu() -> Bool {
        let words = screenText()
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
        let versionProblem = confirmProfile()
        screen("01-before-play")
        if let problem = versionProblem {
            finish("profile_unavailable", problem)
            return
        }

        let play = app.buttons["Play"]
        guard play.waitForExistence(timeout: 6), play.isEnabled else {
            finish("play_unavailable", "The selected profile was visible, but Play was unavailable."); return
        }
        if play.isHittable {
            play.tap()
        } else {
            let frame = play.frame.intersection(app.frame)
            guard !frame.isEmpty && frame.width > 2 && frame.height > 2 else {
                finish("play_unavailable", "Play had no visible bounds."); return
            }
            let delta = CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY)
            point(0, 0).withOffset(delta).tap()
        }
        pressedPlay = true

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
