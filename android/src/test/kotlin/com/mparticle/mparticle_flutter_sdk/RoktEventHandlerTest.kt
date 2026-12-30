package com.mparticle.mparticle_flutter_sdk

import com.rokt.roktsdk.FulfillmentAttributes
import com.rokt.roktsdk.RoktEvent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.mockito.Mockito

class RoktEventHandlerTest {
    private val noOpFulfillment =
        object : FulfillmentAttributes {
            override fun sendAttributes(attributes: Map<String, String>) {}
        }

    @Test
    fun mapsLoadingIndicatorEvents() {
        assertEquals(
            mapOf("event" to "ShowLoadingIndicator", "identifier" to "sub-1"),
            roktEventParams(RoktEvent.ShowLoadingIndicator, "sub-1"),
        )
        assertEquals(
            mapOf("event" to "HideLoadingIndicator", "identifier" to "sub-1"),
            roktEventParams(RoktEvent.HideLoadingIndicator, "sub-1"),
        )
    }

    @Test
    fun mapsPlacementAndEngagementEvents() {
        val cases = listOf(
            "FirstPositiveEngagement" to RoktEvent.FirstPositiveEngagement("p1", noOpFulfillment),
            "OfferEngagement" to RoktEvent.OfferEngagement("p1"),
            "PlacementClosed" to RoktEvent.PlacementClosed("p1"),
            "PlacementCompleted" to RoktEvent.PlacementCompleted("p1"),
            "PlacementFailure" to RoktEvent.PlacementFailure("p1"),
            "PlacementInteractive" to RoktEvent.PlacementInteractive("p1"),
            "PlacementReady" to RoktEvent.PlacementReady("p1"),
            "PositiveEngagement" to RoktEvent.PositiveEngagement("p1"),
        )

        for ((expectedName, event) in cases) {
            assertEquals(
                expectedName,
                mapOf(
                    "event" to expectedName,
                    "placementId" to "p1",
                    "identifier" to "sub-1",
                ),
                roktEventParams(event, "sub-1"),
            )
        }
    }

    @Test
    fun omitsNullPlacementIdAndNullIdentifier() {
        assertEquals(
            mapOf("event" to "PlacementFailure", "identifier" to "sub-1"),
            roktEventParams(RoktEvent.PlacementFailure(null), "sub-1"),
        )
        assertEquals(
            mapOf("event" to "PlacementReady", "placementId" to "p1"),
            roktEventParams(RoktEvent.PlacementReady("p1"), null),
        )
    }

    @Test
    fun mapsInitCompleteOpenUrlAndCartItemInstantPurchase() {
        assertEquals(
            mapOf("event" to "InitComplete", "status" to "true", "identifier" to "sub-1"),
            roktEventParams(RoktEvent.InitComplete(true), "sub-1"),
        )
        assertEquals(
            mapOf("event" to "InitComplete", "status" to "false", "identifier" to "sub-1"),
            roktEventParams(RoktEvent.InitComplete(false), "sub-1"),
        )
        assertEquals(
            mapOf(
                "event" to "OpenUrl",
                "placementId" to "p1",
                "url" to "https://example.com",
                "identifier" to "sub-1",
            ),
            roktEventParams(RoktEvent.OpenUrl("p1", "https://example.com"), "sub-1"),
        )
        assertEquals(
            mapOf(
                "event" to "CartItemInstantPurchase",
                "placementId" to "p1",
                "cartItemId" to "cart-1",
                "catalogItemId" to "cat-1",
                "currency" to "USD",
                "description" to "Item",
                "linkedProductId" to "prod-1",
                "totalPrice" to "19.98",
                "quantity" to "2",
                "unitPrice" to "9.99",
                "identifier" to "sub-1",
            ),
            roktEventParams(
                RoktEvent.CartItemInstantPurchase(
                    identifier = "p1",
                    cartItemId = "cart-1",
                    catalogItemId = "cat-1",
                    currency = "USD",
                    description = "Item",
                    linkedProductId = "prod-1",
                    totalPrice = 19.98,
                    quantity = 2,
                    unitPrice = 9.99,
                ),
                "sub-1",
            ),
        )
    }

    @Test
    fun mapsUnknownEventToUnknownWithoutThrowing() {
        val unknownEvent = Mockito.mock(RoktEvent::class.java)

        assertEquals(
            mapOf("event" to "Unknown", "identifier" to "sub-1"),
            roktEventParams(unknownEvent, "sub-1"),
        )
        assertEquals(
            mapOf("event" to "Unknown"),
            roktEventParams(unknownEvent, null),
        )
    }
}
