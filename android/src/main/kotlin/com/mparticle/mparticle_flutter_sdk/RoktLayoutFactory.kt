package com.mparticle.mparticle_flutter_sdk

import android.content.Context
import com.mparticle.kits.RoktEmbeddedView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class RoktLayoutFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    val nativeViews = mutableMapOf<Int, RoktEmbeddedView>()

    override fun create(
        context: Context?,
        viewId: Int,
        args: Any?,
    ): PlatformView {
        var createdLayout: RoktEmbeddedView? = null
        val roktLayout =
            RoktLayout(
                context = context,
                messenger = messenger,
                viewId = viewId,
                onDispose = {
                    if (createdLayout != null && nativeViews[viewId] === createdLayout) {
                        nativeViews.remove(viewId)
                    }
                },
            )
        createdLayout = roktLayout.layout
        if (createdLayout != null) {
            nativeViews[viewId] = createdLayout
        } else {
            nativeViews.remove(viewId)
        }
        return roktLayout
    }
}
