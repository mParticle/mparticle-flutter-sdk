package com.mparticle.mparticle_flutter_sdk

import android.app.Activity
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.rokt.roktsdk.RoktEvent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedDeque

@RequiresApi(Build.VERSION_CODES.LOLLIPOP)
class RoktEventHandler(private val messenger: BinaryMessenger) {

    private val eventListeners = ConcurrentHashMap<Any?, ConcurrentLinkedDeque<EventChannel.EventSink>>()
    private val eventSubscriptions = mutableMapOf<String, Job?>()

    init {
        setupEventChannel()
    }

    fun subscribeToEvents(events: Flow<RoktEvent>, identifier: String? = null, activity: Activity) {
        val activeJob = eventSubscriptions[identifier.orEmpty()]?.takeIf { it.isActive }
        if (activeJob != null) {
            return
        }
        val owner = activity as? LifecycleOwner ?: return

        val job = owner.lifecycleScope.launch {
            owner.lifecycle.repeatOnLifecycle(Lifecycle.State.CREATED) {
                events.collect { event ->
                    val params = roktEventParams(event, identifier)
                    eventListeners.values.flatten().forEach { listener -> listener.success(params) }
                }
            }
        }
        eventSubscriptions[identifier.orEmpty()] = job
    }

    private fun setupEventChannel() {
        EventChannel(messenger, EVENT_CHANNEL_NAME).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(
                    arguments: Any?,
                    sink: EventChannel.EventSink?,
                ) {
                    sink?.let {
                        val sinks = eventListeners.getOrPut(arguments ?: "") { ConcurrentLinkedDeque() }
                        sinks.addLast(it)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    val sinks = eventListeners[arguments ?: ""]
                    if (sinks?.isNotEmpty() == true) {
                        sinks.removeLast()
                    }
                    if (sinks?.isEmpty() == true) {
                        eventListeners.remove(arguments ?: "")
                    }
                }
            },
        )
    }

    companion object {
        private const val EVENT_CHANNEL_NAME = "MPRoktEvents"
    }
}

internal fun roktEventParams(event: RoktEvent, identifier: String? = null): MutableMap<String, String> {
    val params = mutableMapOf<String, String>()

    val placementId: String? = when (event) {
        is RoktEvent.ShowLoadingIndicator -> {
            params["event"] = "ShowLoadingIndicator"
            null
        }
        is RoktEvent.HideLoadingIndicator -> {
            params["event"] = "HideLoadingIndicator"
            null
        }
        is RoktEvent.FirstPositiveEngagement -> {
            params["event"] = "FirstPositiveEngagement"
            event.identifier
        }
        is RoktEvent.OfferEngagement -> {
            params["event"] = "OfferEngagement"
            event.identifier
        }
        is RoktEvent.PlacementClosed -> {
            params["event"] = "PlacementClosed"
            event.identifier
        }
        is RoktEvent.PlacementCompleted -> {
            params["event"] = "PlacementCompleted"
            event.identifier
        }
        is RoktEvent.PlacementFailure -> {
            params["event"] = "PlacementFailure"
            event.identifier
        }
        is RoktEvent.PlacementInteractive -> {
            params["event"] = "PlacementInteractive"
            event.identifier
        }
        is RoktEvent.PlacementReady -> {
            params["event"] = "PlacementReady"
            event.identifier
        }
        is RoktEvent.PositiveEngagement -> {
            params["event"] = "PositiveEngagement"
            event.identifier
        }
        is RoktEvent.InitComplete -> {
            params["event"] = "InitComplete"
            params["status"] = event.success.toString()
            null
        }
        is RoktEvent.OpenUrl -> {
            params["event"] = "OpenUrl"
            params["url"] = event.url
            event.identifier
        }
        is RoktEvent.CartItemInstantPurchase -> {
            params["event"] = "CartItemInstantPurchase"
            params["cartItemId"] = event.cartItemId
            params["catalogItemId"] = event.catalogItemId
            params["currency"] = event.currency
            params["description"] = event.description
            params["linkedProductId"] = event.linkedProductId
            params["totalPrice"] = event.totalPrice.toString()
            params["quantity"] = event.quantity.toString()
            params["unitPrice"] = event.unitPrice.toString()
            event.identifier
        }
        else -> {
            params["event"] = "Unknown"
            null
        }
    }

    placementId?.let { params["placementId"] = it }
    identifier?.let { params["identifier"] = it }
    return params
}
