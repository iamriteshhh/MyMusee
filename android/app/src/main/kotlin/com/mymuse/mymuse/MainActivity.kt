package com.mymuse.mymuse

import android.Manifest
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val CHANNEL = "com.mymuse/media_store"
        private const val REQUEST_AUDIO_PERMISSION = 4201
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scanCancelled = AtomicBoolean(false)
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkAudioPermission" -> result.success(getAudioPermissionStatus())
                    "requestAudioPermission" -> handleRequestAudioPermission(result)
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        result.success(null)
                    }
                    "cancelScan" -> {
                        scanCancelled.set(true)
                        result.success(null)
                    }
                    "listAudioFolders" -> {
                        executor.execute {
                            try {
                                val folders = queryAudioFolders()
                                mainHandler.post { result.success(folders) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("MEDIA_STORE_ERROR", e.message, null)
                                }
                            }
                        }
                    }
                    "getAlbumArt" -> {
                        val albumId = call.argument<Number>("albumId")?.toLong()
                        if (albumId == null || albumId <= 0L) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            val bytes = loadAlbumArtBytes(albumId)
                            mainHandler.post { result.success(bytes) }
                        }
                    }
                    "scanAudioFiles" -> {
                        @Suppress("UNCHECKED_CAST")
                        val folderFilters = call.argument<List<String>>("folderFilters")
                        scanCancelled.set(false)
                        executor.execute {
                            try {
                                val items = queryAudioFiles(folderFilters)
                                mainHandler.post { result.success(items) }
                            } catch (e: SecurityException) {
                                mainHandler.post {
                                    result.error("PERMISSION_DENIED", e.message, null)
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("MEDIA_STORE_ERROR", e.message, null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requiredAudioPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun getAudioPermissionStatus(): String {
        val permission = requiredAudioPermission()
        val granted = ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) return "granted"
        return "denied"
    }

    private fun handleRequestAudioPermission(result: MethodChannel.Result) {
        val permission = requiredAudioPermission()
        if (ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success("granted")
            return
        }
        if (pendingPermissionResult != null) {
            result.error("PERMISSION_BUSY", "A permission request is already in progress.", null)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, arrayOf(permission), REQUEST_AUDIO_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_AUDIO_PERMISSION) {
            val callback = pendingPermissionResult
            pendingPermissionResult = null
            if (callback != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                if (granted) {
                    callback.success("granted")
                } else {
                    val perm = requiredAudioPermission()
                    val shouldShow = ActivityCompat.shouldShowRequestPermissionRationale(this, perm)
                    callback.success(if (shouldShow) "denied" else "permanentlyDenied")
                }
            }
        }
    }

    private fun queryAudioFolders(): List<String> {
        val folders = LinkedHashSet<String>()
        val projection = arrayOf(MediaStore.Audio.Media.DATA)
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.DURATION} > 0"
        contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            null,
            null,
        )?.use { cursor ->
            val dataIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            while (cursor.moveToNext()) {
                if (dataIdx < 0) continue
                val path = cursor.getString(dataIdx) ?: continue
                val parent = File(path).parent
                if (!parent.isNullOrBlank()) {
                    folders.add(parent)
                }
            }
        }
        return folders.toList().sorted()
    }

    private fun queryAudioFiles(folderFilters: List<String>?): List<Map<String, Any?>> {
        val normalizedFilters = folderFilters
            ?.map { it.trimEnd('/', '\\').lowercase() }
            ?.filter { it.isNotEmpty() }
            ?.toSet()
            .orEmpty()

        val results = ArrayList<Map<String, Any?>>()
        val collection: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.TRACK,
        )

        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.MIME_TYPE} LIKE 'audio/%'"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        contentResolver.query(
            collection,
            projection,
            selection,
            null,
            sortOrder,
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val durationCol = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val sizeCol = cursor.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val modifiedCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
            val addedCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATE_ADDED)
            val mimeCol = cursor.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
            val dataCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            val displayCol = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val albumIdCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val yearCol = cursor.getColumnIndex(MediaStore.Audio.Media.YEAR)
            val trackCol = cursor.getColumnIndex(MediaStore.Audio.Media.TRACK)

            while (cursor.moveToNext()) {
                if (scanCancelled.get()) break

                val id = cursor.getLong(idCol)
                val path = if (dataCol >= 0) cursor.getString(dataCol) else null
                val folderPath = path?.let { File(it).parent }

                if (normalizedFilters.isNotEmpty()) {
                    val lowerFolder = folderPath?.trimEnd('/', '\\')?.lowercase() ?: ""
                    val matched = normalizedFilters.any { filter ->
                        lowerFolder == filter || lowerFolder.startsWith("$filter/")
                    }
                    if (!matched) continue
                }

                val contentUri = ContentUris.withAppendedId(collection, id).toString()
                val rawTitle = if (titleCol >= 0) cursor.getString(titleCol) else null
                val displayName = if (displayCol >= 0) cursor.getString(displayCol) else null
                val artist = if (artistCol >= 0) cursor.getString(artistCol) else null
                val album = if (albumCol >= 0) cursor.getString(albumCol) else null
                val durationMs = if (durationCol >= 0) cursor.getLong(durationCol) else 0L
                val sizeBytes = if (sizeCol >= 0) cursor.getLong(sizeCol) else 0L
                val modifiedSec = if (modifiedCol >= 0) cursor.getLong(modifiedCol) else 0L
                val addedSec = if (addedCol >= 0) cursor.getLong(addedCol) else 0L
                val mime = if (mimeCol >= 0) cursor.getString(mimeCol) else null
                val albumId = if (albumIdCol >= 0) cursor.getLong(albumIdCol) else 0L
                val year = if (yearCol >= 0) cursor.getInt(yearCol) else 0
                val trackNum = if (trackCol >= 0) cursor.getInt(trackCol) else 0

                results.add(
                    mapOf(
                        "mediaStoreId" to id,
                        "albumId" to albumId,
                        "sourceUri" to contentUri,
                        "filePath" to path,
                        "folderPath" to folderPath,
                        "displayName" to displayName,
                        "title" to rawTitle,
                        "artist" to artist,
                        "album" to album,
                        "durationMs" to durationMs,
                        "sizeBytes" to sizeBytes,
                        "modifiedMs" to (modifiedSec * 1000L),
                        "addedMs" to (addedSec * 1000L),
                        "mimeType" to mime,
                        "year" to year,
                        "trackNumber" to trackNum,
                    ),
                )
            }
        }
        return results
    }

    private fun loadAlbumArtBytes(albumId: Long): ByteArray? {
        return try {
            val albumArtUri = ContentUris.withAppendedId(
                Uri.parse("content://media/external/audio/albumart"),
                albumId,
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val bitmap = contentResolver.loadThumbnail(albumArtUri, Size(512, 512), null)
                val stream = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, 85, stream)
                bitmap.recycle()
                stream.toByteArray()
            } else {
                contentResolver.openInputStream(albumArtUri)?.use { it.readBytes() }
            }
        } catch (_: Exception) {
            null
        }
    }

    override fun onDestroy() {
        scanCancelled.set(true)
        executor.shutdownNow()
        super.onDestroy()
    }
}
