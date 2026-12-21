import XCTest

/// UI tests for Neko Storage. These run on the macOS CI simulator BEFORE the
/// IPA is packaged/released; if any test fails, the build fails and no IPA
/// is published. Nothing destructive is tapped: Force Delete entry points
/// are verified to exist, never confirmed.
final class NekoStorageUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Bound every test so one wedged screen fails fast instead of
        // eating the whole CI step timeout (runs #1/#2 hung >30 min).
        executionTimeAllowance = 180
        app = XCUIApplication()

        // Photos permission alert can appear when Scan Photos is tapped.
        // Grant full access when offered so the scan can complete; fall back
        // to any allow/OK style button. Never hang waiting for it.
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

        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: Helpers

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

    /// Tap a tab by its label. Works for the classic bottom tab bar and the
    /// iPad top/sidebar tab styles (falls back to any matching button).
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

    /// Swipe up until the element is hittable (lists live inside ScrollViews).
    private func scrollUntilHittable(_ el: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while !el.isHittable && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    /// Dismiss a system (SpringBoard) Photos permission alert if one is up.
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
        // Also check alerts presented inside the app process.
        for label in preferred {
            let button = app.alerts.buttons[label].firstMatch
            if button.exists && button.isHittable {
                button.tap()
                return
            }
        }
    }

    // MARK: Tests

    /// Launch lands on Dashboard with real device storage numbers.
    func testLaunchShowsDashboardWithDeviceStorage() {
        waitFor("dashboard.header")
        waitFor("dashboard.deviceStorage")
        let total = waitFor("dashboard.totalCapacity")
        // Auto-scan on launch fills real values; "0 bytes" would mean the
        // device storage read failed.
        let deadline = Date().addingTimeInterval(30)
        while total.label.contains("(0 bytes)") && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertFalse(total.label.contains("(0 bytes)"),
                       "Total capacity stayed 0 - device storage scan failed. Label: \(total.label)")
        XCTAssertTrue(element("dashboard.freeSpace").exists,
                      "Free space row missing on Dashboard")
        XCTAssertTrue(element("dashboard.rescan").exists,
                      "Rescan button missing on Dashboard")
        attachScreenshot("01-dashboard")
        XCTAssertEqual(app.state, .runningForeground)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Every tab opens and shows its key screen elements.
    func testAllTabsOpen() {
        waitFor("dashboard.header")

        tapTab("Sandbox")
        waitFor("sandbox.scan")

        tapTab("Folder")
        waitFor("folder.header")
        XCTAssertTrue(element("folder.pick").exists, "Pick Folder button missing")

        tapTab("Photos")
        waitFor("photos.header")
        XCTAssertTrue(element("photos.scan").exists, "Scan Photos button missing")

        tapTab("Report")
        waitFor("report.header")
        XCTAssertTrue(element("report.generate").exists, "Generate Report button missing")

        tapTab("Dashboard")
        waitFor("dashboard.header")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Scan Sandbox completes (areas + largest-files list or empty state),
    /// and the Force Delete entry points exist. Nothing is deleted.
    func testSandboxScanCompletesAndForceDeleteEntryPointsExist() {
        waitFor("dashboard.header")
        tapTab("Sandbox")

        let scanButton = waitFor("sandbox.scan")
        // Dashboard auto-scan may still be running (button shows Working...).
        let deadline = Date().addingTimeInterval(60)
        while !scanButton.isEnabled && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(scanButton.isEnabled, "Scan Sandbox button never became enabled")
        scanButton.tap()

        // Completion = Areas card appears (scan finished, no crash).
        waitFor("sandbox.areas", timeout: 60)

        // Largest-files list or its empty state must be present.
        let listHeader = element("fileList.header")
        let emptyState = element("fileList.empty")
        let listDeadline = Date().addingTimeInterval(30)
        while !listHeader.exists && !emptyState.exists && Date() < listDeadline {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(listHeader.exists || emptyState.exists,
                      "Neither largest-files list nor empty state appeared after sandbox scan")

        if listHeader.exists {
            // Force Delete flow entry point: Select toggle above the list.
            let selectToggle = element("fileList.selectToggle")
            XCTAssertTrue(selectToggle.waitForExistence(timeout: 10),
                          "Select button missing above largest-files list")
            scrollUntilHittable(selectToggle)
            if selectToggle.isHittable {
                selectToggle.tap()
                // Select mode controls appear; Force Delete button exists but
                // is disabled with zero selection and is NEVER tapped here.
                XCTAssertTrue(element("fileList.selectAll").waitForExistence(timeout: 10),
                              "Select All missing in select mode")
                XCTAssertTrue(element("fileList.deselect").exists,
                              "Deselect missing in select mode")
                let forceDelete = element("sandbox.forceDelete")
                let fdDeadline = Date().addingTimeInterval(15)
                while !forceDelete.exists && Date() < fdDeadline {
                    app.swipeUp()
                    Thread.sleep(forTimeInterval: 0.5)
                }
                XCTAssertTrue(forceDelete.exists,
                              "Force Delete button missing in select mode")
                XCTAssertFalse(forceDelete.isEnabled,
                               "Force Delete must stay disabled with nothing selected")
                // Leave select mode without deleting anything. The toggle is
                // above the current scroll position, so swipe back down.
                var backSwipes = 0
                while !selectToggle.isHittable && backSwipes < 8 {
                    app.swipeDown()
                    backSwipes += 1
                }
                if selectToggle.isHittable { selectToggle.tap() }
            }
        }

        // Cleanup entry point exists (verified only, never tapped).
        let forceClear = element("sandbox.forceClearAll")
        let fcDeadline = Date().addingTimeInterval(15)
        while !forceClear.exists && Date() < fcDeadline {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(forceClear.exists, "Force Clear All button missing in Cleanup card")
        attachScreenshot("02-sandbox-after-scan")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Generate Report produces the plain-text report.
    func testGenerateReportShowsReportText() {
        waitFor("dashboard.header")
        tapTab("Report")
        let generate = waitFor("report.generate")
        generate.tap()
        let reportText = waitFor("report.text", timeout: 15)
        XCTAssertTrue(reportText.label.contains("NEKO STORAGE REPORT"),
                      "Report text did not contain the report header. Label starts: \(reportText.label.prefix(120))")
        XCTAssertTrue(reportText.label.contains("DEVICE"),
                      "Report text missing DEVICE section")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Scan Photos handles the permission prompt and finishes (totals card)
    /// or lands in the denied state - either way, no hang and no crash.
    func testPhotosScanHandlesPermissionAndCompletes() {
        waitFor("dashboard.header")
        tapTab("Photos")
        let scan = waitFor("photos.scan")
        scan.tap()

        // Poll: dismiss the system permission alert if it appears, wait for
        // the Library Totals card (granted) or the denied message.
        let totals = element("photos.libraryTotals")
        let denied = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Photos access is denied")).firstMatch
        let deadline = Date().addingTimeInterval(60)
        while !totals.exists && !denied.exists && Date() < deadline {
            dismissSystemPhotosAlertIfPresent()
            // A tap on the app also triggers the interruption monitor.
            if !totals.exists && !denied.exists {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(totals.exists || denied.exists,
                      "Photos scan neither completed nor showed the denied state within 60s")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
