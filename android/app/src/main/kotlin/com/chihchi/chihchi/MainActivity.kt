package com.chihchi.chihchi

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.view.InputDevice
import android.view.MotionEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var gamepad: MethodChannel? = null
    private var lastAxes: Triple<Float, Float, Float>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gamepad = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chihchi/gamepad")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chihchi/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "isTv" -> result.success(isTv())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * A game controller's left stick and triggers, passed on for smooth steering. The event is not
     * consumed, so Android still turns the stick into arrow keys for menus.
     */
    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.isFromSource(InputDevice.SOURCE_JOYSTICK) && event.action == MotionEvent.ACTION_MOVE) {
            val x = event.getAxisValue(MotionEvent.AXIS_X)
            val gas = maxOf(event.getAxisValue(MotionEvent.AXIS_RTRIGGER), event.getAxisValue(MotionEvent.AXIS_GAS))
            val brake = maxOf(event.getAxisValue(MotionEvent.AXIS_LTRIGGER), event.getAxisValue(MotionEvent.AXIS_BRAKE))
            val axes = Triple(x, gas, brake)
            if (axes != lastAxes) {
                lastAxes = axes
                gamepad?.invokeMethod("axes", mapOf("x" to x.toDouble(), "gas" to gas.toDouble(), "brake" to brake.toDouble()))
            }
        }
        return super.dispatchGenericMotionEvent(event)
    }

    /** Android TV / Google TV: the TV UI mode, or a device that declares the leanback feature. */
    private fun isTv(): Boolean {
        val uiMode = getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
        if (uiMode?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION) return true
        return packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }
}
