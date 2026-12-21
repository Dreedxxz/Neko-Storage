import XCTest

/// Full-function UI tests for Neko Storage. These run on the macOS CI
/// simulator BEFORE the IPA is packaged/released; if any test fails, the
/// build fails and no IPA is published. Destructive functions are exercised
/// for real, but only on seeded test data (DEBUG-only "-nekoSeedTestData"
/// launch argument; the seed code is compiled out of Release builds).
final class NekoStorageUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Bound every test so one wedged screen fails fast instead of
        // eating the whole CI step timeout (runs #1/#2 hung >30 min).
        executionTimeAllowance = 240
        app = XCUIApplication()

        // Photos permission alert can appear when Scan Photos is tapped.
        addUIInterruptionMonitor(withDescription: "Photos permission") { alert in
            let preferred = ["Allow Full Access", "Allow Access to All Photos",
                             "Allow", "OK"]
            for label in preferred {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    return true
                }
            }
            return false
        }
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app = nil
    }

    // MARK: Launch helpers

    private func launch(seed: Bool = false, extraArgs: [String] = []) {
        var args: [String] = []
        if seed { args.append("-nekoSeedTestData") }
        args += extraArgs
        app.launchArguments = args
        app.launch()
    }

    // MARK: Element helpers

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @discardableResult
    private func waitFor(_ identifier: String, timeout: TimeInterval = 30,
                         file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let el = element(identifier)
        XCTAssertTrue(el.waitForExistence(timeout: timeout),
                      "Element '\(identifier)' did not appear within \(timeout)s",
                      file: file, line: line)
        return el
    }

    private func tapTab(_ label: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let tabBarButton = app.tabBars.buttons[label].firstMatch
        if tabBarButton.waitForExistence(timeout: 5) {
            tabBarButton.tap()
            return
        }
        let anyButton = app.buttons[label].firstMatch
        XCTAssertTrue(anyButton.waitForExistence(timeout: 10),
                      "Tab '\(label)' not found", file: file, line: line)
        anyButton.tap()
    }

    /// Swipe until the element is hittable, searching down first then up.
    @discardableResult
    private func scrollUntilHittable(_ el: XCUIElement, maxSwipes: Int = 16) -> Bool {
        if el.isHittable { return true }
        for _ in 0..<maxSwipes {
            // Short drags so the target is not skipped past between checks.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                .press(forDuration: 0.05,
                       thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38)))
            if el.isHittable { return true }
        }
        for _ in 0..<maxSwipes {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
                .press(forDuration: 0.05,
                       thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)))
            if el.isHittable { return true }
        }
        return el.isHittable
    }

    @discardableResult
    private func scrollToAndTap(_ identifier: String, timeout: TimeInterval = 30,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let el = waitFor(identifier, timeout: timeout, file: file, line: line)
        XCTAssertTrue(scrollUntilHittable(el),
                      "Element '\(identifier)' never became hittable", file: file, line: line)
        el.tap()
        return el
    }

    private func waitUntilEnabled(_ el: XCUIElement, timeout: TimeInterval = 60,
                                  file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while !el.isEnabled && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(el.isEnabled, "Element never became enabled", file: file, line: line)
    }

    /// Tap a confirmation-dialog button by label. The dialog button is the
    /// last hittable match (the card button that opened it may share a label).
    private func tapDialogButton(_ label: String, timeout: TimeInterval = 15,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            // Prefer a button inside a presented sheet/alert (the dialog)
            // over a same-label card button behind it.
            let scoped = app.sheets.buttons.matching(NSPredicate(format: "label == %@", label))
                .allElementsBoundByIndex.filter { $0.isHittable }
                + app.alerts.buttons.matching(NSPredicate(format: "label == %@", label))
                .allElementsBoundByIndex.filter { $0.isHittable }
            let hittable = scoped.isEmpty
                ? query.allElementsBoundByIndex.filter { $0.isHittable }
                : scoped
            if let button = hittable.last {
                // Give the dialog animation a beat so the tap lands on it.
                Thread.sleep(forTimeInterval: 0.6)
                button.tap()
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("Dialog button '\(label)' did not appear", file: file, line: line)
    }

    private func firstInt(in label: String) -> Int {
        let digits = label.split(whereSeparator: { !$0.isNumber })
        return digits.first.flatMap { Int($0) } ?? -1
    }

    /// Assert the delete-result sheet, then dismiss it.
    private func assertResultSheet(deletedAtLeast: Int, timeout: TimeInterval = 30,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let deleted = waitFor("deleteResult.deleted", timeout: timeout, file: file, line: line)
        let count = firstInt(in: deleted.label)
        XCTAssertGreaterThanOrEqual(count, deletedAtLeast,
                                    "Result sheet deleted count \(count) < \(deletedAtLeast). Label: \(deleted.label)",
                                    file: file, line: line)
        let freed = element("deleteResult.freed")
        XCTAssertTrue(freed.exists, "Result sheet missing space-freed row", file: file, line: line)
        XCTAssertFalse(freed.label.contains("(0 bytes)"),
                       "Result sheet freed 0 bytes. Label: \(freed.label)", file: file, line: line)
        attachScreenshot("result-\(count)-deleted")
        scrollToAndTap("deleteResult.done", file: file, line: line)
        let deadline = Date().addingTimeInterval(10)
        while element("deleteResult.deleted").exists && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func dismissSystemPhotosAlertIfPresent() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let preferred = ["Allow Full Access", "Allow Access to All Photos",
                         "Allow", "OK"]
        for label in preferred {
            let button = springboard.buttons[label].firstMatch
            if button.exists && button.isHittable {
                button.tap()
                return
            }
        }
        for label in preferred {
            let button = app.alerts.buttons[label].firstMatch
            if button.exists && button.isHittable {
                button.tap()
                return
            }
        }
    }

    private func scanSandboxAndWait() {
        tapTab("Sandbox")
        let scanButton = waitFor("sandbox.scan")
        waitUntilEnabled(scanButton)
        scrollUntilHittable(scanButton)
        scanButton.tap()
        waitFor("sandbox.areas", timeout: 60)
    }

    // MARK: Dashboard + tabs (original coverage, kept)

    func testLaunchShowsDashboardWithDeviceStorageAndRescan() {
        launch()
        waitFor("dashboard.header")
        waitFor("dashboard.deviceStorage")
        let total = waitFor("dashboard.totalCapacity")
        let deadline = Date().addingTimeInterval(30)
        while total.label.contains("(0 bytes)") && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertFalse(total.label.contains("(0 bytes)"),
                       "Total capacity stayed 0 - device storage scan failed. Label: \(total.label)")
        XCTAssertTrue(element("dashboard.freeSpace").exists)
        // Rescan actually runs and completes.
        let rescan = element("dashboard.rescan")
        waitUntilEnabled(rescan)
        scrollUntilHittable(rescan)
        rescan.tap()
        waitUntilEnabled(rescan)
        XCTAssertFalse(element("dashboard.totalCapacity").label.contains("(0 bytes)"))
        attachScreenshot("01-dashboard")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testAllTabsOpen() {
        launch()
        waitFor("dashboard.header")
        tapTab("Sandbox")
        waitFor("sandbox.scan")
        tapTab("Folder")
        waitFor("folder.header")
        XCTAssertTrue(element("folder.pick").exists)
        tapTab("Photos")
        waitFor("photos.header")
        XCTAssertTrue(element("photos.scan").exists)
        tapTab("Report")
        waitFor("report.header")
        XCTAssertTrue(element("report.generate").exists)
        tapTab("Dashboard")
        waitFor("dashboard.header")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testRotationLandscapeAndBack() {
        launch()
        waitFor("dashboard.header")
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(element("dashboard.header").waitForExistence(timeout: 10),
                      "Dashboard header missing in landscape")
        XCTAssertTrue(element("dashboard.deviceStorage").exists,
                      "Device storage card missing in landscape")
        attachScreenshot("landscape-dashboard")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(element("dashboard.header").waitForExistence(timeout: 10),
                      "Dashboard header missing back in portrait")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Sandbox seeded functions

    func testSandboxSeededScanDetailAndForceDeleteActual() {
        launch(seed: true)
        waitFor("dashboard.header")
        scanSandboxAndWait()

        // Seeded largest file is visible; tap opens its detail sheet.
        scrollToAndTap("fileRow.NekoSeed_BigVideo.mp4")
        let detailTitle = waitFor("fileDetail.title", timeout: 15)
        XCTAssertEqual(detailTitle.label, "NekoSeed_BigVideo.mp4")
        attachScreenshot("file-detail")
        scrollToAndTap("fileDetail.done")
        Thread.sleep(forTimeInterval: 1)

        // Select two seeded Documents files and Force Delete them for real.
        scrollToAndTap("fileList.selectToggle")
        XCTAssertTrue(element("fileList.selectAll").waitForExistence(timeout: 10))
        scrollToAndTap("fileRow.NekoSeed_BigVideo.mp4")
        scrollToAndTap("fileRow.NekoSeed_Doc.pdf")
        let forceDelete = waitFor("sandbox.forceDelete")
        XCTAssertTrue(scrollUntilHittable(forceDelete))
        XCTAssertTrue(forceDelete.isEnabled,
                      "Force Delete must enable once files are selected")
        attachScreenshot("sandbox-force-delete-selected")
        forceDelete.tap()
        tapDialogButton("Force Delete 2 Items")
        assertResultSheet(deletedAtLeast: 2)

        // After automatic rescan the deleted files are gone from the list.
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(element("fileRow.NekoSeed_BigVideo.mp4").exists,
                       "Deleted seeded video still in largest-files list")
        XCTAssertFalse(element("fileRow.NekoSeed_Doc.pdf").exists,
                       "Deleted seeded doc still in largest-files list")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testForceClearAllActual() {
        launch(seed: true)
        waitFor("dashboard.header")
        scanSandboxAndWait()
        scrollToAndTap("sandbox.forceClearAll")
        tapDialogButton("Force Clear Caches + Temporary")
        // Seeded cache + tmp files guarantee at least 2 deletions.
        assertResultSheet(deletedAtLeast: 2)
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testClearCachesAndTemporaryActual() {
        launch(seed: true)
        waitFor("dashboard.header")
        scanSandboxAndWait()
        scrollToAndTap("sandbox.clearCaches")
        tapDialogButton("Clear Caches")
        assertResultSheet(deletedAtLeast: 1)
        scrollToAndTap("sandbox.clearTemporary")
        tapDialogButton("Clear Temporary")
        assertResultSheet(deletedAtLeast: 1)
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Folder functions

    func testFolderPickerAppearsAndCancels() {
        launch()
        waitFor("dashboard.header")
        tapTab("Folder")
        scrollToAndTap("folder.pick")
        // System document picker: Browse UI with a Cancel button.
        let cancel = app.buttons["Cancel"].firstMatch
        let browse = app.staticTexts["Browse"].firstMatch
        let deadline = Date().addingTimeInterval(20)
        while !cancel.exists && !browse.exists && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(cancel.exists || browse.exists,
                      "System folder picker did not appear")
        attachScreenshot("folder-picker")
        if cancel.exists && cancel.isHittable {
            cancel.tap()
        } else {
            app.swipeDown()
        }
        waitFor("folder.header", timeout: 15)
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testSeededFolderScanDuplicatesVerifyAndForceDeleteActual() {
        launch(seed: true, extraArgs: ["-nekoSeedFolder"])
        waitFor("dashboard.header")
        tapTab("Folder")
        scrollToAndTap("folder.rescan")
        waitFor("folder.summary", timeout: 60)
        attachScreenshot("folder-seeded-scan")

        // Duplicate candidates: seeded identical dup-report.txt pair.
        let duplicates = waitFor("folder.duplicates", timeout: 30)
        XCTAssertTrue(scrollUntilHittable(duplicates),
                      "Duplicate Candidates card never became visible")
        XCTAssertTrue(app.staticTexts["dup-report.txt"].firstMatch.exists,
                      "Seeded duplicate group not shown")
        scrollToAndTap("folder.verifyDuplicates")
        let verdict = waitFor("folder.hashVerdict", timeout: 30)
        XCTAssertTrue(verdict.label.contains("Confirmed identical"),
                      "SHA-256 verdict was: \(verdict.label)")
        attachScreenshot("folder-duplicates-verified")

        // Force Delete a seeded folder file for real.
        scrollToAndTap("fileList.selectToggle")
        scrollToAndTap("fileRow.delete-me.bin")
        let forceDelete = waitFor("folder.forceDelete")
        XCTAssertTrue(scrollUntilHittable(forceDelete))
        XCTAssertTrue(forceDelete.isEnabled)
        forceDelete.tap()
        tapDialogButton("Force Delete 1 Items")
        assertResultSheet(deletedAtLeast: 1)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(element("fileRow.delete-me.bin").exists,
                       "Deleted seeded folder file still in list")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Photos functions

    func testPhotosScanHandlesPermissionAndCompletes() {
        launch()
        waitFor("dashboard.header")
        tapTab("Photos")
        let scan = waitFor("photos.scan")
        scan.tap()
        let totals = element("photos.libraryTotals")
        let denied = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Photos access is denied")).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while !totals.exists && !denied.exists && Date() < deadline {
            dismissSystemPhotosAlertIfPresent()
            if !totals.exists && !denied.exists {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(totals.exists || denied.exists,
                      "Photos scan neither completed nor showed the denied state within 60s")
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testSeededPhotosScanAndForceDeleteActual() {
        launch(seed: true, extraArgs: ["-nekoSeedPhotos"])
        waitFor("dashboard.header")
        tapTab("Photos")

        // Scan (granting permission) until the 2 seeded images are counted.
        var photoCount = -1
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            let scan = waitFor("photos.scan")
            if scan.isEnabled {
                scrollUntilHittable(scan)
                scan.tap()
            }
            let totalsDeadline = Date().addingTimeInterval(20)
            while !element("photos.libraryTotals").exists && Date() < totalsDeadline {
                dismissSystemPhotosAlertIfPresent()
                Thread.sleep(forTimeInterval: 1)
            }
            if element("photos.photoCount").exists {
                photoCount = firstInt(in: element("photos.photoCount").label)
                if photoCount >= 2 { break }
            }
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertGreaterThanOrEqual(photoCount, 2,
                                    "Seeded photos never appeared in scan (count \(photoCount))")
        attachScreenshot("photos-seeded-scan")

        // Select the largest item and Force Delete it for real.
        scrollToAndTap("photos.selectToggle")
        scrollToAndTap("photos.row.0")
        let forceDelete = waitFor("photos.forceDelete")
        XCTAssertTrue(scrollUntilHittable(forceDelete))
        XCTAssertTrue(forceDelete.isEnabled)
        forceDelete.tap()
        tapDialogButton("Force Delete 1 Items")

        // iOS system confirmation prompt (SpringBoard) - tap Delete.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deleteLabels = ["Delete Photo", "Delete 1 Photo", "Delete Items", "Delete"]
        let promptDeadline = Date().addingTimeInterval(30)
        var tappedSystemDelete = false
        while Date() < promptDeadline && !tappedSystemDelete {
            for label in deleteLabels {
                let button = springboard.buttons[label].firstMatch
                if button.exists && button.isHittable {
                    button.tap()
                    tappedSystemDelete = true
                    break
                }
                let inApp = app.alerts.buttons[label].firstMatch
                if inApp.exists && inApp.isHittable {
                    inApp.tap()
                    tappedSystemDelete = true
                    break
                }
                let plain = app.buttons.matching(
                    NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
                    .filter { $0.isHittable }
                if let button = plain.last {
                    button.tap()
                    tappedSystemDelete = true
                    break
                }
            }
            if element("deleteResult.deleted").exists { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        assertResultSheet(deletedAtLeast: 1, timeout: 45)

        // Count drops by one after the automatic rescan.
        let countDeadline = Date().addingTimeInterval(60)
        var newCount = -1
        while Date() < countDeadline {
            if element("photos.photoCount").exists {
                newCount = firstInt(in: element("photos.photoCount").label)
                if newCount == photoCount - 1 { break }
            }
            app.swipeDown()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertEqual(newCount, photoCount - 1,
                       "Photo count should drop by 1 after Force Delete (\(photoCount) -> \(newCount))")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: Report functions

    func testGenerateReportCopyAndShare() {
        launch(seed: true)
        waitFor("dashboard.header")
        tapTab("Report")
        let generate = waitFor("report.generate")
        generate.tap()
        let reportText = waitFor("report.text", timeout: 15)
        XCTAssertTrue(reportText.label.contains("NEKO STORAGE REPORT"))
        XCTAssertTrue(reportText.label.contains("DEVICE"))

        // Copy actually copies (button flips to the copied state).
        scrollToAndTap("report.copy")
        let copyButton = element("report.copy")
        let deadline = Date().addingTimeInterval(10)
        while !copyButton.label.contains("Copied") && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(copyButton.label.contains("Copied"),
                      "Copy button never showed copied state. Label: \(copyButton.label)")

        // Share sheet appears, then dismiss it. Detection is broad: the
        // sheet container identifier, a system sheet, or any activity
        // button that only exists inside UIActivityViewController.
        scrollToAndTap("report.share")
        let activityLabels = ["Copy", "Save to Files", "AirDrop", "Print",
                              "Add to Reading List", "Markup"]
        func shareSheetVisible() -> Bool {
            if element("report.shareSheet").exists { return true }
            if app.sheets.firstMatch.exists { return true }
            for label in activityLabels {
                let button = app.buttons.matching(
                    NSPredicate(format: "label CONTAINS %@", label)).firstMatch
                if button.exists && button.isHittable { return true }
            }
            return false
        }
        var shareVisible = false
        for attempt in 0..<2 {
            let shareDeadline = Date().addingTimeInterval(15)
            while Date() < shareDeadline {
                if shareSheetVisible() { shareVisible = true; break }
                Thread.sleep(forTimeInterval: 0.5)
            }
            if shareVisible { break }
            if attempt == 0 {
                // First tap may have landed during scroll settling; retry once.
                scrollToAndTap("report.share")
            }
        }
        XCTAssertTrue(shareVisible, "Share sheet did not appear")
        attachScreenshot("report-share-sheet")
        // Dismiss: tap outside the popover/sheet, fall back to swipe down.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.08)).tap()
        Thread.sleep(forTimeInterval: 1)
        if app.sheets.firstMatch.exists || element("report.shareSheet").exists {
            app.swipeDown()
            Thread.sleep(forTimeInterval: 1)
        }
        if element("report.shareSheet").exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
                .press(forDuration: 0.05,
                       thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            Thread.sleep(forTimeInterval: 1)
        }
        waitFor("report.generate", timeout: 15)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
