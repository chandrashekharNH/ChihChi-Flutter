package com.chihchi.chihchi

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Photos on a TV for My Photo Puzzle. Android TVs have no photo picker (only a stub that does
 * nothing), so on TVs up to Android 12 ChihChi lists the TV's own pictures (USB stick or TV
 * storage) and shows them in its own grid. Newer TVs use the system photo picker when they have
 * one. Pictures are only read for the puzzle; nothing is saved or sent anywhere.
 */
class TvPhotos(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPermission: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "source" -> result.success(source())
            "hasPermission" -> result.success(hasPermission())
            "requestPermission" -> requestPermission(result)
            "list" -> background(result) { list() }
            "thumbnail" -> background(result) { thumbnail(call.argument<Number>("id")!!.toLong()) }
            "read" -> background(result) { read(call.argument<Number>("id")!!.toLong()) }
            else -> result.notImplemented()
        }
    }

    /** "browser" (ChihChi's own grid), "system" (the TV's photo picker) or "none". */
    private fun source(): String {
        if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.S_V2) return "browser"
        val intent = Intent(MediaStore.ACTION_PICK_IMAGES)
        val handlers = activity.packageManager.queryIntentActivities(intent, 0)
        val real = handlers.any { !it.activityInfo.packageName.contains("frameworkpackagestubs") }
        return if (real) "system" else "none"
    }

    private fun hasPermission(): Boolean =
        activity.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) return result.success(true)
        pendingPermission?.success(false)
        pendingPermission = result
        activity.requestPermissions(arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE), REQUEST)
    }

    /** From MainActivity.onRequestPermissionsResult. */
    fun onPermissionResult(requestCode: Int, grants: IntArray): Boolean {
        if (requestCode != REQUEST) return false
        pendingPermission?.success(grants.isNotEmpty() && grants[0] == PackageManager.PERMISSION_GRANTED)
        pendingPermission = null
        return true
    }

    /** The newest pictures first (at most 300). */
    private fun list(): List<Long> {
        val ids = ArrayList<Long>()
        val projection = arrayOf(MediaStore.Images.Media._ID)
        activity.contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, projection, null, null,
            "${MediaStore.Images.Media.DATE_ADDED} DESC"
        )?.use { cursor ->
            val column = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            while (cursor.moveToNext() && ids.size < 300) ids.add(cursor.getLong(column))
        }
        return ids
    }

    private fun uri(id: Long): Uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)

    private fun orientation(id: Long): Int {
        activity.contentResolver.query(uri(id), arrayOf(MediaStore.Images.Media.ORIENTATION), null, null, null)?.use {
            if (it.moveToFirst()) return it.getInt(0)
        }
        return 0
    }

    private fun thumbnail(id: Long): ByteArray? {
        val bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try { activity.contentResolver.loadThumbnail(uri(id), Size(320, 320), null) } catch (e: Exception) { null }
        } else {
            decode(id, 320)
        }
        return bitmap?.let { jpeg(rotated(it, orientation(id)), 80) }
    }

    /** The picture, at most 2048 px on its longest side, upright. */
    private fun read(id: Long): ByteArray? = decode(id, 2048)?.let { jpeg(rotated(it, orientation(id)), 92) }

    private fun decode(id: Long, longest: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        activity.contentResolver.openInputStream(uri(id))?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= longest) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        return activity.contentResolver.openInputStream(uri(id))?.use { BitmapFactory.decodeStream(it, null, options) }
    }

    private fun rotated(bitmap: Bitmap, degrees: Int): Bitmap {
        if (degrees % 360 == 0) return bitmap
        val matrix = Matrix().apply { postRotate(degrees.toFloat()) }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    }

    private fun jpeg(bitmap: Bitmap, quality: Int): ByteArray =
        ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it) }.toByteArray()

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            val value = try { work() } catch (e: Exception) { null }
            main.post { result.success(value) }
        }
    }

    companion object {
        private const val REQUEST = 4207
    }
}
