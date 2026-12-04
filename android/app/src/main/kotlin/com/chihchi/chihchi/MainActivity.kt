package com.chihchi.chihchi

import android.app.ActivityManager
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.view.InputDevice
import android.view.MotionEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var gamepad: MethodChannel? = null
    private var lastAxes: Triple<Float, Float, Float>? = null
    private var photos: TvPhotos? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gamepad = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chihchi/gamepad")
        photos = TvPhotos(this).also {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chihchi/tv_photos").setMethodCallHandler(it)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chihchi/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "isTv" -> result.success(isTv())
                "isAmazon" -> result.success(isAmazon())
                "isLowPower" -> result.success(isLowPower())
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (photos?.onPermissionResult(requestCode, grantResults) != true) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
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

    /**
     * Older or smaller TVs (under 3 GB of memory, or older than Android 9) struggle with the app's
     * full-screen effects, so the app turns on its lighter look there.
     */
    private fun isLowPower(): Boolean {
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager ?: return false
        if (activityManager.isLowRamDevice) return true
        val memory = ActivityManager.MemoryInfo().also { activityManager.getMemoryInfo(it) }
        return memory.totalMem < 3L * 1024 * 1024 * 1024 || Build.VERSION.SDK_INT < Build.VERSION_CODES.P
    }

    /**
     * Android TV / Google TV / Fire TV: the TV UI mode, or a device that declares the leanback (or
     * Fire TV) feature.
     */
    private fun isTv(): Boolean {
        val uiMode = getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
        if (uiMode?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION) return true
        return packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            packageManager.hasSystemFeature(FIRE_TV_FEATURE)
    }

    /**
     * A Fire TV or Fire tablet (made by Amazon, no Google Play), or an install from the Amazon
     * Appstore. These get the free levels only: there is no Google Play to buy Full Adventure from.
     */
    private fun isAmazon(): Boolean {
        if (Build.MANUFACTURER.equals("Amazon", ignoreCase = true)) return true
        if (packageManager.hasSystemFeature(FIRE_TV_FEATURE)) return true
        return installer() == AMAZON_APPSTORE
    }

    private fun installer(): String? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            packageManager.getInstallSourceInfo(packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            packageManager.getInstallerPackageName(packageName)
        }
    } catch (e: Exception) {
        null
    }

    private companion object {
        const val FIRE_TV_FEATURE = "amazon.hardware.fire_tv"
        const val AMAZON_APPSTORE = "com.amazon.venezia"
    }
}
