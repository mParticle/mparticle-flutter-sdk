import Foundation
import RoktContracts
import XCTest
@testable import mparticle_flutter_sdk

final class RoktEventHandlerTests: XCTestCase {
    func testLoadingIndicatorAndEmbeddedSizeEvents() {
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent.ShowLoadingIndicator(), identifier: "sub-1"),
            ["event": "ShowLoadingIndicator", "identifier": "sub-1"]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent.HideLoadingIndicator(), identifier: "sub-1"),
            ["event": "HideLoadingIndicator", "identifier": "sub-1"]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.EmbeddedSizeChanged(identifier: "p1", updatedHeight: 412.5),
                identifier: "sub-1"
            ),
            ["event": "EmbeddedSizeChanged", "identifier": "sub-1"]
        )
    }

    func testPlacementAndEngagementEvents() {
        let cases: [(String, RoktEvent)] = [
            ("FirstPositiveEngagement", RoktEvent.FirstPositiveEngagement(identifier: "p1")),
            ("OfferEngagement", RoktEvent.OfferEngagement(identifier: "p1")),
            ("PlacementClosed", RoktEvent.PlacementClosed(identifier: "p1")),
            ("PlacementCompleted", RoktEvent.PlacementCompleted(identifier: "p1")),
            ("PlacementFailure", RoktEvent.PlacementFailure(identifier: "p1")),
            ("PlacementInteractive", RoktEvent.PlacementInteractive(identifier: "p1")),
            ("PlacementReady", RoktEvent.PlacementReady(identifier: "p1")),
            ("PositiveEngagement", RoktEvent.PositiveEngagement(identifier: "p1")),
        ]

        for (expectedName, event) in cases {
            XCTAssertEqual(
                RoktEventHandler.eventParams(for: event, identifier: "sub-1"),
                ["event": expectedName, "placementId": "p1", "identifier": "sub-1"],
                expectedName
            )
        }

        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent.PlacementFailure(identifier: nil), identifier: "sub-1"),
            ["event": "PlacementFailure", "identifier": "sub-1"]
        )
    }

    func testInitCompleteAndOpenUrl() {
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent.InitComplete(success: true), identifier: "sub-1"),
            ["event": "InitComplete", "status": "true", "identifier": "sub-1"]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent.InitComplete(success: false), identifier: "sub-1"),
            ["event": "InitComplete", "status": "false", "identifier": "sub-1"]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.OpenUrl(identifier: "p1", url: "https://example.com"),
                identifier: "sub-1"
            ),
            ["event": "OpenUrl", "placementId": "p1", "url": "https://example.com", "identifier": "sub-1"]
        )
    }

    func testShoppableAdsEvents() {
        let purchase = RoktEvent.CartItemInstantPurchase(
            identifier: "p1",
            name: "Item",
            cartItemId: "cart-1",
            catalogItemId: "cat-1",
            currency: "USD",
            description: "Test item",
            linkedProductId: "prod-1",
            providerData: "provider",
            quantity: NSDecimalNumber(string: "2"),
            totalPrice: NSDecimalNumber(string: "19.98"),
            unitPrice: NSDecimalNumber(string: "9.99")
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: purchase, identifier: "sub-1"),
            [
                "event": "CartItemInstantPurchase",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "currency": "USD",
                "description": "Test item",
                "linkedProductId": "prod-1",
                "totalPrice": "19.98",
                "quantity": "2",
                "unitPrice": "9.99",
                "identifier": "sub-1",
            ]
        )

        let sparsePurchase = RoktEvent.CartItemInstantPurchase(
            identifier: "p1",
            name: nil,
            cartItemId: "cart-1",
            catalogItemId: "cat-1",
            currency: "USD",
            description: "Test item",
            linkedProductId: nil,
            providerData: "provider",
            quantity: nil,
            totalPrice: nil,
            unitPrice: nil
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: sparsePurchase, identifier: "sub-1"),
            [
                "event": "CartItemInstantPurchase",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "currency": "USD",
                "description": "Test item",
                "identifier": "sub-1",
            ]
        )

        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.CartItemInstantPurchaseInitiated(
                    identifier: "p1",
                    catalogItemId: "cat-1",
                    cartItemId: "cart-1"
                ),
                identifier: "sub-1"
            ),
            [
                "event": "CartItemInstantPurchaseInitiated",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "identifier": "sub-1",
            ]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.CartItemInstantPurchaseFailure(
                    identifier: "p1",
                    catalogItemId: "cat-1",
                    cartItemId: "cart-1",
                    error: "declined"
                ),
                identifier: "sub-1"
            ),
            [
                "event": "CartItemInstantPurchaseFailure",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "error": "declined",
                "identifier": "sub-1",
            ]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.CartItemInstantPurchaseFailure(
                    identifier: "p1",
                    catalogItemId: "cat-1",
                    cartItemId: "cart-1",
                    error: nil
                ),
                identifier: "sub-1"
            ),
            [
                "event": "CartItemInstantPurchaseFailure",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "identifier": "sub-1",
            ]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.InstantPurchaseDismissal(identifier: "p1"),
                identifier: "sub-1"
            ),
            [
                "event": "InstantPurchaseDismissal",
                "placementId": "p1",
                "identifier": "sub-1",
            ]
        )
        XCTAssertEqual(
            RoktEventHandler.eventParams(
                for: RoktEvent.CartItemDevicePay(
                    identifier: "p1",
                    catalogItemId: "cat-1",
                    cartItemId: "cart-1",
                    paymentProvider: "applePay"
                ),
                identifier: "sub-1"
            ),
            [
                "event": "CartItemDevicePay",
                "placementId": "p1",
                "cartItemId": "cart-1",
                "catalogItemId": "cat-1",
                "paymentProvider": "applePay",
                "identifier": "sub-1",
            ]
        )
    }

    func testUnknownEventMapsToUnknown() {
        XCTAssertEqual(
            RoktEventHandler.eventParams(for: RoktEvent(), identifier: "sub-1"),
            ["event": "Unknown", "identifier": "sub-1"]
        )
    }
}
