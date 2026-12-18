import XCTest

final class StageLifecycle: XCTestCase {
  @MainActor func testRotationAndRecovery() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
    let device = XCUIDevice.shared
    device.orientation = .portrait
    defer { device.orientation = .portrait }
    app.launch()
    func action(_ identifier: String) -> XCUIElement {
      let control = app.buttons[identifier].firstMatch
      XCTAssertTrue(control.waitForExistence(timeout: 12), identifier)
      let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: control)
      XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed, identifier)
      return control
    }
    func snapshot(_ name: String) {
      // XCUIApplication can crop the rotated app to the portrait coordinate space.
      let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      picture.name = name
      picture.lifetime = .keepAlways
      add(picture)
    }
    action("studio.instruments").tap()
    snapshot("Stage portrait")
    action("stage.record").tap()
    _ = action("stage.stop-recording")
    device.orientation = .landscapeLeft
    _ = action("stage.stop-recording")
    XCTAssertGreaterThan(app.frame.width, app.frame.height)
    snapshot("Recording in landscape")
    device.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
    app.activate()
    _ = action("stage.record")
    device.orientation = .portrait
    action("stage.studio").tap()
    _ = action("studio.instruments")
    XCTAssertLessThan(app.frame.width, app.frame.height)
    let bar = action("studio.bar")
    XCTAssertEqual(bar.value as? String, "1")
    XCTAssertGreaterThanOrEqual(bar.frame.width, 24)
    snapshot("Returned to Studio")
  }
}
