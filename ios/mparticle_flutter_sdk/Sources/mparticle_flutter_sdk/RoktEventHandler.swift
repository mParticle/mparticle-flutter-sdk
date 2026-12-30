//
//  RoktEventHandler.swift
//  rokt_sdk
//
//  Copyright 2020 Rokt Pte Ltd
//
//  Licensed under the Rokt Software Development Kit (SDK) Terms of Use
//  Version 2.0 (the "License");
//
//  You may not use this file except in compliance with the License.
//
//  You may obtain a copy of the License at https://rokt.com/sdk-license-2-0/

import Foundation
import Flutter
import mParticle_Apple_SDK
import RoktContracts

class RoktEventHandler: NSObject, FlutterStreamHandler {

    private var eventListeners: [String: [FlutterEventSink]] = [:]
    private var subscribedIdentifiers: Set<String> = []
    private let eventQueue = DispatchQueue(label: "com.mparticle.rokt.event.queue")
    private let EVENT_CHANNEL_NAME = "MPRoktEvents"

    init(messenger: FlutterBinaryMessenger) {
        super.init()
        setupEventChannel(messenger: messenger)
    }

    private func setupEventChannel(messenger: FlutterBinaryMessenger) {
        let eventChannel = FlutterEventChannel(name: EVENT_CHANNEL_NAME, binaryMessenger: messenger)
        eventChannel.setStreamHandler(self)
    }

    func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
        eventQueue.sync {
            let key = String(describing: arguments ?? "nil")
            var sinks = eventListeners[key] ?? []
            sinks.append(eventSink)
            eventListeners[key] = sinks
        }
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventQueue.sync {
            let key = String(describing: arguments ?? "nil")
            if var sinks = eventListeners[key], !sinks.isEmpty {
                sinks.removeLast()
                if sinks.isEmpty {
                    eventListeners.removeValue(forKey: key)
                } else {
                    eventListeners[key] = sinks
                }
            }
        }
        return nil
    }


    func subscribeToEvents(identifier: String) {
        let shouldSubscribe = eventQueue.sync {
            if subscribedIdentifiers.contains(identifier) {
                return false
            }
            subscribedIdentifiers.insert(identifier)
            return true
        }

        guard shouldSubscribe else {
            return
        }

        MParticle.sharedInstance().rokt.events(identifier) { event in
            let params = RoktEventHandler.eventParams(for: event, identifier: identifier)

            let allSinks = self.eventQueue.sync {
                return Array(self.eventListeners.values.joined())
            }

            allSinks.forEach { listener in
                DispatchQueue.main.async {
                    listener(params)
                }
            }
        }
    }

    static func eventParams(for event: RoktEvent, identifier: String) -> [String: String] {
        var params: [String: String] = ["identifier": identifier]

        switch event {
        case is RoktEvent.ShowLoadingIndicator:
            params["event"] = "ShowLoadingIndicator"
        case is RoktEvent.HideLoadingIndicator:
            params["event"] = "HideLoadingIndicator"
        case let e as RoktEvent.FirstPositiveEngagement:
            params["event"] = "FirstPositiveEngagement"
            params["placementId"] = e.identifier
        case let e as RoktEvent.OfferEngagement:
            params["event"] = "OfferEngagement"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PlacementClosed:
            params["event"] = "PlacementClosed"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PlacementCompleted:
            params["event"] = "PlacementCompleted"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PlacementFailure:
            params["event"] = "PlacementFailure"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PlacementInteractive:
            params["event"] = "PlacementInteractive"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PlacementReady:
            params["event"] = "PlacementReady"
            params["placementId"] = e.identifier
        case let e as RoktEvent.PositiveEngagement:
            params["event"] = "PositiveEngagement"
            params["placementId"] = e.identifier
        case let e as RoktEvent.InitComplete:
            params["event"] = "InitComplete"
            params["status"] = e.success ? "true" : "false"
        case let e as RoktEvent.OpenUrl:
            params["event"] = "OpenUrl"
            params["placementId"] = e.identifier
            params["url"] = e.url
        case is RoktEvent.EmbeddedSizeChanged:
            params["event"] = "EmbeddedSizeChanged"
        case let e as RoktEvent.CartItemInstantPurchase:
            params["event"] = "CartItemInstantPurchase"
            params["placementId"] = e.identifier
            params["cartItemId"] = e.cartItemId
            params["catalogItemId"] = e.catalogItemId
            params["currency"] = e.currency
            params["description"] = e.description
            params["linkedProductId"] = e.linkedProductId
            params["totalPrice"] = e.totalPrice?.stringValue
            params["quantity"] = e.quantity?.stringValue
            params["unitPrice"] = e.unitPrice?.stringValue
        case let e as RoktEvent.CartItemInstantPurchaseInitiated:
            params["event"] = "CartItemInstantPurchaseInitiated"
            params["placementId"] = e.identifier
            params["cartItemId"] = e.cartItemId
            params["catalogItemId"] = e.catalogItemId
        case let e as RoktEvent.CartItemInstantPurchaseFailure:
            params["event"] = "CartItemInstantPurchaseFailure"
            params["placementId"] = e.identifier
            params["cartItemId"] = e.cartItemId
            params["catalogItemId"] = e.catalogItemId
            params["error"] = e.error
        case let e as RoktEvent.InstantPurchaseDismissal:
            params["event"] = "InstantPurchaseDismissal"
            params["placementId"] = e.identifier
        case let e as RoktEvent.CartItemDevicePay:
            params["event"] = "CartItemDevicePay"
            params["placementId"] = e.identifier
            params["cartItemId"] = e.cartItemId
            params["catalogItemId"] = e.catalogItemId
            params["paymentProvider"] = e.paymentProvider
        default:
            params["event"] = "Unknown"
        }

        return params
    }
}
