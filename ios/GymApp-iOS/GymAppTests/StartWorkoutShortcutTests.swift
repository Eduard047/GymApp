import UIKit
import XCTest
@testable import GymApp

final class StartWorkoutShortcutTests: XCTestCase {
    private typealias S = StartWorkoutShortcut
    /// Private center: the host app's own shell must not see (and consume) the test's requests.
    private let center = NotificationCenter()

    func testRoutingDecisionTable() {
        // No request pending.
        XCTAssertEqual(S.action(requestPending: false, hasAccount: true, hasDraft: true, age: 0), .none)
        // Signed out / no account: plain launch, request dropped.
        XCTAssertEqual(S.action(requestPending: true, hasAccount: false, hasDraft: false, age: 0), .drop)
        XCTAssertEqual(S.action(requestPending: true, hasAccount: false, hasDraft: true, age: 1), .drop)
        // Active draft: open it immediately.
        XCTAssertEqual(S.action(requestPending: true, hasAccount: true, hasDraft: true, age: 0), .openActiveWorkout)
        // No draft yet: settle, then open the plan editor.
        XCTAssertEqual(S.action(requestPending: true, hasAccount: true, hasDraft: false, age: 0.1), .wait)
        XCTAssertEqual(
            S.action(requestPending: true, hasAccount: true, hasDraft: false, age: S.settleDelay),
            .openWorkoutEditor
        )
        // Stale request is dropped even with an account.
        XCTAssertEqual(
            S.action(requestPending: true, hasAccount: true, hasDraft: true, age: S.pendingTimeout + 0.1),
            .drop
        )
    }

    func testOnlyTheStartWorkoutItemTypeIsRecognised() {
        XCTAssertTrue(S.isStartWorkout(UIApplicationShortcutItem(type: S.itemType, localizedTitle: "x")))
        XCTAssertFalse(S.isStartWorkout(UIApplicationShortcutItem(type: S.itemType + ".x", localizedTitle: "x")))
    }

    @MainActor
    func testHandleStashesAndConsumeClearsTheRequest() {
        S.consume()
        XCTAssertFalse(S.handle(UIApplicationShortcutItem(type: "other", localizedTitle: "x"), center: center))
        XCTAssertNil(S.pendingSince)
        XCTAssertTrue(S.handle(UIApplicationShortcutItem(type: S.itemType, localizedTitle: "x"), center: center))
        XCTAssertNotNil(S.pendingSince)
        S.consume()
        XCTAssertNil(S.pendingSince)
    }

    @MainActor
    func testColdLaunchItemHandledTwiceStashesOneRequest() throws {
        S.consume()
        let item = UIApplicationShortcutItem(type: S.itemType, localizedTitle: "x")
        S.handleConnection(shortcutItem: nil, center: center)
        XCTAssertNil(S.pendingSince)
        XCTAssertTrue(S.handle(item, center: center)) // application(_:configurationForConnecting:)
        let first = try XCTUnwrap(S.pendingSince)
        XCTAssertTrue(S.handle(item, center: center)) // scene(_:willConnectTo:options:)
        S.handleConnection(shortcutItem: item, center: center)
        XCTAssertEqual(S.pendingSince, first)
        S.consume()
        XCTAssertNil(S.pendingSince)
    }

    func testDuplicateWindow() {
        XCTAssertFalse(S.isDuplicate(pendingAge: nil))
        XCTAssertTrue(S.isDuplicate(pendingAge: 0.05))
        XCTAssertTrue(S.isDuplicate(pendingAge: S.pendingTimeout))
        XCTAssertFalse(S.isDuplicate(pendingAge: S.pendingTimeout + 0.1))
    }
}
