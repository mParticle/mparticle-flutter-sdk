package com.mparticle.mparticle_flutter_sdk

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.activity.ComponentActivity
import com.mparticle.internal.Logger
import com.mparticle.kits.RoktEmbeddedView
import com.mparticle.kits.RoktLayoutDimensionCallBack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import java.util.Collections
import java.util.IdentityHashMap
import kotlin.math.abs

internal const val UNSUPPORTED_EMBEDDED_HOST_MESSAGE =
    "Embedded Rokt offers on Android require FlutterFragmentActivity " +
        "(or another ComponentActivity). Skipping RoktLayout to avoid crashing."

internal fun findHostActivity(context: Context?): Activity? {
    val visited = Collections.newSetFromMap(IdentityHashMap<Context, Boolean>())
    var current = context
    while (current is ContextWrapper && visited.add(current)) {
        if (current is Activity) return current
        current = current.baseContext
    }
    return null
}

internal fun supportsEmbeddedRoktHost(context: Context?): Boolean {
    val hostActivity = findHostActivity(context)
    if (hostActivity is ComponentActivity) {
        return true
    }
    val hostDescription = hostActivity?.javaClass?.name ?: context?.javaClass?.name ?: "null"
    try {
        Logger.error("$UNSUPPORTED_EMBEDDED_HOST_MESSAGE Found $hostDescription.")
    } catch (_: Exception) {
        // Avoid crashing unsupported-host creation if a custom Logger handler throws.
    }
    return false
}

class RoktLayout @JvmOverloads constructor(
    context: Context?,
    messenger: BinaryMessenger,
    viewId: Int,
    private val onDispose: (() -> Unit)? = null,
) : PlatformView,
    RoktLayoutDimensionCallBack {
    internal val isSupportedHost: Boolean = supportsEmbeddedRoktHost(context)
    val layout: RoktEmbeddedView? =
        if (isSupportedHost && context != null) {
            RoktEmbeddedView(context)
        } else {
            null
        }
    // When context is non-null, return an inert empty FrameLayout so PlatformView#getView()
    // stays non-null while keeping the RoktEmbeddedView? JVM return type.
    private val fallbackView: RoktEmbeddedView? =
        if (!isSupportedHost && context != null) {
            RoktEmbeddedView(context)
        } else {
            null
        }
    private var lastHeight = 0
    private val channel: MethodChannel = MethodChannel(messenger, "rokt_layout_$viewId")

    init {
        layout?.dimensionCallBack = this
    }

    private fun sendUpdatedHeight(height: Double) {
        val map: MutableMap<String, Any> = mutableMapOf()
        map[VIEW_HEIGHT_LISTENER_PARAM] = height
        channel.invokeMethod(VIEW_HEIGHT_LISTENER, map)
    }

    override fun getView(): RoktEmbeddedView? = layout ?: fallbackView

    override fun dispose() {
        layout?.dimensionCallBack = null
        channel.setMethodCallHandler(null)
        onDispose?.invoke()
    }

    companion object {
        private const val VIEW_HEIGHT_LISTENER = "viewHeightListener"
        private const val VIEW_HEIGHT_LISTENER_PARAM = "size"
        private const val OUT_OF_SYNC_HEIGHT_DIFF = 1
    }

    override fun onHeightChanged(height: Int) {
        if (abs(lastHeight - height) >= OUT_OF_SYNC_HEIGHT_DIFF) {
            lastHeight = height
            sendUpdatedHeight(lastHeight.toDouble())
        }
    }
}
