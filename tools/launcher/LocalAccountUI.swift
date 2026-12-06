import XCTest
import Vision

final class TitleUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: titleBundleID)
    private var selectedVersion = false
    private var pressedPlay = false
    private let username = "SimPlayer"
    private var enteredUsername = false
    private var choseLocal = false
    private var acceptedWarning = false
    private var selectedLocal = false
    private var identityEvidence = ""
    private var launchAction = ""
    private var visibleError = ""
    private var menuMarkers: [String] = []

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
            "username": username, "usernameEntered": enteredUsername,
            "localOptionChosen": choseLocal, "localWarningAccepted": acceptedWarning,
            "selectedLocal": selectedLocal, "localIdentityEvidence": identityEvidence,
            "localLaunchAction": launchAction, "finalVisibleError": visibleError,
            "titleMenuMarkers": menuMarkers, "gameTitleVerified": outcome == "game_title"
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
    private func gameMenuMarkers() -> [String] {
        let words = screenText()
        let groups = [["singleplayer", "play demo world"], ["multiplayer", "reset demo world"],
                      ["options", "quit game", "realms"]]
        let found = groups.compactMap { alternatives in
            alternatives.first { marker in words.contains { $0.contains(marker) } }
        }
        return found.count == groups.count ? found : []
    }

    private func chooseLocalAccount() -> String? {
        let add = app.cells.containing(.staticText, identifier: "Add account").firstMatch
        guard add.waitForExistence(timeout: 10), add.isHittable else { return "The Add account row was unavailable." }
        add.tap()
        let local = app.buttons["Local account"]
        guard local.waitForExistence(timeout: 8), local.isHittable else { return "The Local account option was unavailable." }
        screen("03-local-choice")
        local.tap()
        choseLocal = true

        let warning = app.staticTexts["Offline mode is now Local mode."]
        let field = app.alerts.textFields["Username"]
        if warning.waitForExistence(timeout: 5) {
            screen("04-local-warning")
            let ok = app.buttons["OK"].firstMatch
            guard ok.exists && ok.isHittable else { return "The Local mode notice had no available OK button." }
            ok.tap()
            acceptedWarning = true
        }
        guard field.waitForExistence(timeout: 8), field.isHittable else { return "The local username prompt was unavailable." }
        field.tap()
        field.typeText(username)
        guard field.value as? String == username else { return "The username field did not contain SimPlayer." }
        let ok = app.alerts.buttons["OK"].firstMatch
        guard ok.exists && ok.isHittable else { return "The local username confirmation was unavailable." }
        screen("05-local-name")
        ok.tap()
        enteredUsername = true
        return nil
    }

    private func noteAccountButton() {
        let header = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", username, "Local account")).firstMatch
        if header.exists {
            selectedLocal = true
            identityEvidence = "The launcher account button identified SimPlayer as a Local account."
        }
    }

    private func observeLocalLaunch() {
        let deadline = Date().addingTimeInterval(titleSeconds)
        let allowReplay = Date().addingTimeInterval(5)
        var pickedRow = false
        var tappedAgain = false
        let play = app.buttons["Play"]
        let details = app.buttons["Details"]
        repeat {
            guard app.state == .runningForeground else {
                finish("app_left_foreground", "The launcher left the foreground after confirming the local username."); return
            }
            noteAccountButton()
            let alert = app.alerts.firstMatch
            if alert.exists && !alert.textFields.firstMatch.exists {
                let texts = alert.staticTexts.allElementsBoundByIndex.map { $0.label }.filter { !$0.isEmpty }
                visibleError = texts.joined(separator: " ")
                if visibleError.isEmpty { visibleError = alert.label }
                let message = visibleError.lowercased()
                if message.contains("local account") && message.contains("switch to an online account") {
                    selectedLocal = true
                    if identityEvidence.isEmpty {
                        identityEvidence = "The install request identified the submitted SimPlayer session as a local account."
                    }
                    if launchAction.isEmpty { launchAction = "Play continued after local account selection." }
                    finish("local_install_requires_online_account", visibleError); return
                }
                finish("launcher_alert", visibleError); return
            }
            let row = app.cells.containing(.staticText, identifier: username).firstMatch
            if !pickedRow && row.exists && row.isHittable && row.staticTexts["Local account"].exists {
                row.tap()
                pickedRow = true
                continue
            }
            if selectedLocal && details.exists && details.isHittable && launchAction.isEmpty {
                launchAction = "Play continued after account selection and the download controls appeared."
            }
            if selectedLocal && !tappedAgain && launchAction.isEmpty && Date() >= allowReplay &&
                play.exists && play.isHittable && play.isEnabled {
                play.tap()
                tappedAgain = true
                launchAction = "Tapped Play with SimPlayer selected."
                continue
            }
            if !play.isHittable && !details.isHittable {
                menuMarkers = gameMenuMarkers()
                if !menuMarkers.isEmpty {
                    if launchAction.isEmpty { launchAction = "The game continued after account selection." }
                    finish("game_title", "The rendered game showed controls from three independent title-menu groups."); return
                }
            }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date() < deadline
        finish("no_title_before_timeout", "The observation period expired after confirming the local username.")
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

        if let problem = chooseLocalAccount() {
            finish("local_account_unavailable", problem)
            return
        }
        observeLocalLaunch()
    }
}
