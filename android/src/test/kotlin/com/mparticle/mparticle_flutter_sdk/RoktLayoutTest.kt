package com.mparticle.mparticle_flutter_sdk

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.activity.ComponentActivity
import androidx.fragment.app.FragmentActivity
import com.mparticle.internal.Logger
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.mockito.Mockito

class RoktLayoutTest {
    private lateinit var previousLogHandler: Logger.AbstractLogHandler
    private lateinit var logHandler: RecordingLogHandler

    @Before
    fun setUp() {
        previousLogHandler = Logger.getLogHandler()
        logHandler = RecordingLogHandler()
        Logger.setLogHandler(logHandler)
    }

    @After
    fun tearDown() {
        Logger.setLogHandler(previousLogHandler)
    }

    @Test
    fun nonComponentActivityLogsErrorAndSkipsEmbeddedHost() {
        val unsupportedActivity = FakeNonComponentActivity()

        val supported = supportsEmbeddedRoktHost(unsupportedActivity)

        assertFalse(supported)
        assertEquals(1, logHandler.errors.size)
        val guidance = logHandler.errors[0].substringBefore(" Found ", "")
        assertTrue(guidance.contains("FlutterFragmentActivity"))
        assertTrue(guidance.contains("ComponentActivity"))
        assertTrue(logHandler.errors[0].contains(FakeNonComponentActivity::class.java.name))
    }

    @Test
    fun wrappedNonComponentActivityLogsErrorAndSkipsEmbeddedHost() {
        val wrapped = TestContextWrapper(FakeNonComponentActivity())

        val supported = supportsEmbeddedRoktHost(wrapped)

        assertFalse(supported)
        assertEquals(1, logHandler.errors.size)
        val guidance = logHandler.errors[0].substringBefore(" Found ", "")
        assertTrue(guidance.contains("FlutterFragmentActivity"))
        assertTrue(guidance.contains("ComponentActivity"))
        assertTrue(logHandler.errors[0].contains(FakeNonComponentActivity::class.java.name))
    }

    @Test
    fun nullContextLogsErrorAndSkipsEmbeddedHost() {
        val supported = supportsEmbeddedRoktHost(null)

        assertFalse(supported)
        assertEquals(1, logHandler.errors.size)
        assertTrue(logHandler.errors[0].contains("FlutterFragmentActivity"))
        assertTrue(logHandler.errors[0].contains("ComponentActivity"))
    }

    @Test
    fun componentActivityIsSupportedWithoutError() {
        val componentActivity = Mockito.mock(ComponentActivity::class.java)

        val supported = supportsEmbeddedRoktHost(componentActivity)

        assertTrue(supported)
        assertTrue(logHandler.errors.isEmpty())
    }

    @Test
    fun wrappedComponentActivityIsSupportedWithoutError() {
        val wrapped = TestContextWrapper(Mockito.mock(ComponentActivity::class.java))

        val supported = supportsEmbeddedRoktHost(wrapped)

        assertTrue(supported)
        assertTrue(logHandler.errors.isEmpty())
    }

    @Test
    fun fragmentActivityIsSupportedWithoutError() {
        val fragmentActivity = Mockito.mock(FragmentActivity::class.java)

        val supported = supportsEmbeddedRoktHost(fragmentActivity)

        assertTrue(supported)
        assertTrue(logHandler.errors.isEmpty())
    }

    @Test
    fun wrappedFragmentActivityIsSupportedWithoutError() {
        val wrapped = TestContextWrapper(Mockito.mock(FragmentActivity::class.java))

        val supported = supportsEmbeddedRoktHost(wrapped)

        assertTrue(supported)
        assertTrue(logHandler.errors.isEmpty())
    }

    @Test
    fun cyclicContextWrappersTerminateAndSkipEmbeddedHost() {
        val first = MutableContextWrapper()
        val second = MutableContextWrapper()
        first.wrapped = second
        second.wrapped = first

        val supported = supportsEmbeddedRoktHost(first)

        assertFalse(supported)
        assertEquals(1, logHandler.errors.size)
        assertTrue(logHandler.errors[0].contains("FlutterFragmentActivity"))
        assertTrue(logHandler.errors[0].contains("ComponentActivity"))
    }

    private class FakeNonComponentActivity : Activity()

    private class TestContextWrapper(
        private val wrapped: Context,
    ) : ContextWrapper(wrapped) {
        override fun getBaseContext(): Context = wrapped
    }

    private class MutableContextWrapper : ContextWrapper(null) {
        var wrapped: Context? = null

        override fun getBaseContext(): Context? = wrapped
    }

    private class RecordingLogHandler : Logger.AbstractLogHandler() {
        val errors = mutableListOf<String>()

        override fun isADBLoggable(
            tag: String,
            logLevel: Int,
        ): Boolean = true

        override fun verbose(
            error: Throwable?,
            message: String,
        ) {}

        override fun info(
            error: Throwable?,
            message: String,
        ) {}

        override fun debug(
            error: Throwable?,
            message: String,
        ) {}

        override fun warning(
            error: Throwable?,
            message: String,
        ) {}

        override fun error(
            error: Throwable?,
            message: String,
        ) {
            errors.add(message)
        }
    }
}
