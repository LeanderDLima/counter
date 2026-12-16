#!/usr/bin/env python3
"""Run after `flutter create` in CI. Makes the generated Android project ours:

* camera permission for scanning
* INTERNET permission removed, even if a library asks for it (the privacy proof)
* app name COUNTER, minSdk 24
* MainActivity with a tiny channel for max brightness + keep screen awake
* a pixel 'C' launcher icon
"""
import glob
import os
import re
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANDROID = os.path.join(ROOT, "android")


def patch_manifest():
    path = os.path.join(ANDROID, "app", "src", "main", "AndroidManifest.xml")
    s = open(path, encoding="utf-8").read()
    if "xmlns:tools" not in s:
        s = s.replace(
            'xmlns:android="http://schemas.android.com/apk/res/android"',
            'xmlns:android="http://schemas.android.com/apk/res/android"\n    xmlns:tools="http://schemas.android.com/tools"',
            1,
        )
    perms = (
        '    <uses-permission android:name="android.permission.CAMERA" />\n'
        '    <uses-feature android:name="android.hardware.camera" android:required="false" />\n'
        '    <!-- COUNTER never goes online. This removes INTERNET even if a library asks for it. -->\n'
        '    <uses-permission android:name="android.permission.INTERNET" tools:node="remove" />\n'
        '    <!-- Files you attach are copied into COUNTER itself, so no storage permissions. -->\n'
        '    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove" />\n'
        '    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES" tools:node="remove" />\n'
        '    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO" tools:node="remove" />\n'
        '    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO" tools:node="remove" />\n'
    )
    perms += (
        '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n'
        '    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />\n'
        '    <!-- Doors-open reminders on the minute (asked once, only when you add a ticket) -->\n'
        '    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />\n'
        '    <!-- Tap phones to share a card: this phone acts as an NFC tag for a moment. -->\n'
        '    <uses-permission android:name="android.permission.NFC" />\n'
        '    <uses-permission android:name="android.permission.VIBRATE" />\n'
        '    <!-- Android 16 Live Updates: a ticket counting down in the status bar -->\n'
        '    <uses-permission android:name="android.permission.POST_PROMOTED_NOTIFICATIONS" />\n'
        '    <uses-feature android:name="android.hardware.nfc" android:required="false" />\n'
        '    <uses-feature android:name="android.hardware.nfc.hce" android:required="false" />\n'

    )
    if "android.permission.CAMERA" not in s:
        s = s.replace("<application", perms + "    <application", 1)
    if "counter_links" not in s:
        links = (
            '            <!-- counter_links: shortcuts, widget, tile, NFC tags -->\n'
            '            <meta-data android:name="flutter_deeplinking_enabled" android:value="false" />\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.VIEW" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <category android:name="android.intent.category.BROWSABLE" />\n'
            '                <data android:scheme="counter" />\n'
            '            </intent-filter>\n'
            '            <intent-filter>\n'
            '                <action android:name="android.nfc.action.NDEF_DISCOVERED" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:scheme="counter" />\n'
            '            </intent-filter>\n'
            '            <intent-filter>\n'
            '                <action android:name="android.nfc.action.NDEF_DISCOVERED" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:scheme="https" android:host="leanderdlima.github.io" android:pathPrefix="/counter/s" />\n'
            '            </intent-filter>\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.VIEW" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <category android:name="android.intent.category.BROWSABLE" />\n'
            '                <data android:scheme="content" android:mimeType="application/octet-stream" />\n'
            '                <data android:scheme="file" android:mimeType="application/octet-stream" />\n'
            '            </intent-filter>\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.VIEW" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:scheme="content" android:host="*" android:mimeType="*/*" android:pathPattern=".*\\\\.counter" />\n'
            '                <data android:scheme="file" android:host="*" android:mimeType="*/*" android:pathPattern=".*\\\\.counter" />\n'
            '            </intent-filter>\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.SEND" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:mimeType="application/octet-stream" />\n'
            '            </intent-filter>\n'
            '            <intent-filter android:label="Add to COUNTER">\n'
            '                <action android:name="android.intent.action.SEND" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:mimeType="image/*" />\n'
            '            </intent-filter>\n'
            '            <intent-filter android:label="Add to COUNTER">\n'
            '                <action android:name="android.intent.action.SEND" />\n'
            '                <action android:name="android.intent.action.VIEW" />\n'
            '                <category android:name="android.intent.category.DEFAULT" />\n'
            '                <data android:mimeType="application/pdf" />\n'
            '            </intent-filter>\n'
        )
        s = s.replace("        </activity>", links + "        </activity>", 1)
        parts = (
            '        <service android:name=".CounterTile" android:exported="true" android:label="COUNTER"\n'
            '            android:icon="@drawable/ic_counter_tile"\n'
            '            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">\n'
            '            <intent-filter><action android:name="android.service.quicksettings.action.QS_TILE" /></intent-filter>\n'
            '        </service>\n'
            '        <receiver android:name=".CounterWidget" android:exported="false" android:label="COUNTER">\n'
            '            <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE" /></intent-filter>\n'
            '            <meta-data android:name="android.appwidget.provider" android:resource="@xml/counter_widget_info" />\n'
            '        </receiver>\n'
            '        <receiver android:name=".CounterLive" android:exported="false" />\n'
            '        <service android:name=".CounterNfc" android:exported="true"\n'
            '            android:permission="android.permission.BIND_NFC_SERVICE">\n'
            '            <intent-filter><action android:name="android.nfc.cardemulation.action.HOST_APDU_SERVICE" /></intent-filter>\n'
            '            <meta-data android:name="android.nfc.cardemulation.host_apdu_service" android:resource="@xml/counter_nfc" />\n'
            '        </service>\n'
            '        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />\n'
            # the Open card / Tomorrow / Done buttons on a reminder
            '        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />\n'
            '        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.BOOT_COMPLETED" />\n'
            '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />\n'
            '                <action android:name="android.intent.action.QUICKBOOT_POWERON" />\n'
            '                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON" />\n'
            '            </intent-filter>\n'
            '        </receiver>\n'
        )
        s = s.replace("    </application>", parts + "    </application>", 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="COUNTER"', s, count=1)
    open(path, "w", encoding="utf-8").write(s)
    print("manifest patched")


def patch_gradle():
    for name in ("build.gradle.kts", "build.gradle"):
        path = os.path.join(ANDROID, "app", name)
        if not os.path.exists(path):
            continue
        s = open(path, encoding="utf-8").read()
        s = s.replace("minSdk = flutter.minSdkVersion", "minSdk = 24")
        s = s.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 24")
        # permanent signing key, when the workflow wrote android/key.properties
        if os.path.exists(os.path.join(ANDROID, "key.properties")) and "counterRelease" not in s:
            if name.endswith(".kts"):
                s = s.replace("buildTypes {", """signingConfigs {
        create("counterRelease") {
            val p = Properties()
            p.load(rootProject.file("key.properties").inputStream())
            storeFile = file(p.getProperty("storeFile"))
            val pw = (System.getenv("KEYSTORE_PASSWORD") ?: "").trimEnd()
            storePassword = pw
            keyAlias = p.getProperty("keyAlias")
            keyPassword = pw
        }
    }

    buildTypes {""", 1)
                s = s.replace('signingConfig = signingConfigs.getByName("debug")',
                              'signingConfig = signingConfigs.getByName("counterRelease")')
                # inside android { } the name `java` means the Java extension, so import it up top
                if "import java.util.Properties" not in s:
                    s = "import java.util.Properties\n" + s
            else:
                s = s.replace("buildTypes {", """signingConfigs {
        counterRelease {
            def p = new Properties()
            p.load(rootProject.file("key.properties").newInputStream())
            storeFile file(p['storeFile'])
            storePassword System.getenv('KEYSTORE_PASSWORD')
            keyAlias p['keyAlias']
            keyPassword System.getenv('KEYSTORE_PASSWORD')
        }
    }

    buildTypes {""", 1)
                s = s.replace("signingConfig signingConfigs.debug", "signingConfig signingConfigs.counterRelease")
            print("release signing: permanent key")
        # newer androidx and notification libraries compile against API 37
        s = s.replace("compileSdk = flutter.compileSdkVersion", "compileSdk = 37")
        s = s.replace("compileSdkVersion flutter.compileSdkVersion", "compileSdkVersion 37")
        # built for Android 16, so Live Updates (Samsung's Live notifications) can list COUNTER
        s = s.replace("targetSdk = flutter.targetSdkVersion", "targetSdk = 36")
        s = s.replace("targetSdkVersion flutter.targetSdkVersion", "targetSdkVersion 36")
        # local notifications need core library desugaring
        if "CoreLibraryDesugaring" not in s:
            if name.endswith(".kts"):
                s = s.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
                s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
            else:
                s = s.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
                s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"

        open(path, "w", encoding="utf-8").write(s)
        print("gradle patched:", name)


MAIN_ACTIVITY = """package {pkg}

import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {{
    private var launchChannel: MethodChannel? = null
    private var initialLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {{
        initialLink = linkOf(intent)
        super.onCreate(savedInstanceState)
    }}

    override fun onNewIntent(intent: Intent) {{
        super.onNewIntent(intent)
        setIntent(intent)
        val l = linkOf(intent)
        if (l != null) launchChannel?.invokeMethod("launch", l)
    }}

    private var pendingFile: ByteArray? = null

    // Block tap-to-pay: while a card is shown, NFC reader mode stops the phone
    // acting as a bank card. Paused while COUNTER itself is sharing by NFC.
    private var payBlock = false
    private var nfcSharing = false

    private fun applyPayBlock() {{
        val a = android.nfc.NfcAdapter.getDefaultAdapter(this) ?: return
        try {{
            if (payBlock && !nfcSharing) {{
                val f = android.nfc.NfcAdapter.FLAG_READER_NFC_A or android.nfc.NfcAdapter.FLAG_READER_NFC_B or
                    android.nfc.NfcAdapter.FLAG_READER_NFC_F or android.nfc.NfcAdapter.FLAG_READER_NFC_V or
                    android.nfc.NfcAdapter.FLAG_READER_NFC_BARCODE or android.nfc.NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK or
                    android.nfc.NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS
                a.enableReaderMode(this, {{ _ -> }}, f, null)
            }} else {{
                a.disableReaderMode(this)
            }}
        }} catch (e: Exception) {{ }}
    }}

    override fun onResume() {{
        super.onResume()
        if (payBlock && !nfcSharing) applyPayBlock()
    }}

    private fun linkOf(i: Intent?): String? {{
        if (i == null) return null
        val uri: Uri? = when (i.action) {{
            Intent.ACTION_SEND -> if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            else -> i.data
        }}
        val d = uri ?: return null
        if (d.scheme == "counter" || d.scheme == "counterdev") return d.toString()
        // a card shared by tapping phones, as its web address
        if (d.scheme == "https" && d.host == "leanderdlima.github.io" && (d.path ?: "").startsWith("/counter/s")) {{
            val f = d.encodedFragment ?: return null
            return "counter://shared/" + f
        }}
        if (d.scheme == "content" || d.scheme == "file") {{
            return try {{
                contentResolver.openInputStream(d)?.use {{ s ->
                    val bytes = s.readBytes()
                    if (bytes.size > 40 * 1024 * 1024) null else {{
                        pendingFile = bytes
                        if (i.action == Intent.ACTION_SEND && (i.type ?: "").startsWith("image/")) "counter://image"
                        else "counter://file"
                    }}
                }}
            }} catch (e: Exception) {{
                null
            }}
        }}
        return null
    }}

    private fun shortcut(id: String, label: String, link: String): ShortcutInfo =
        ShortcutInfo.Builder(this, id)
            .setShortLabel(label)
            .setLongLabel(label)
            .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher))
            .setIntent(Intent(Intent.ACTION_VIEW, Uri.parse(link), this, MainActivity::class.java))
            .build()

    private fun setShortcuts(cards: List<*>?) {{
        if (Build.VERSION.SDK_INT < 25) return
        val sm = getSystemService(ShortcutManager::class.java) ?: return
        val list = mutableListOf(
            shortcut("search", "Search", "counter://search"),
            shortcut("scan", "Scan a card", "counter://scan")
        )
        cards?.forEach {{ m ->
            val mm = m as? Map<*, *> ?: return@forEach
            val id = mm["id"] as? String ?: return@forEach
            val name = (mm["name"] as? String ?: "Card").take(20)
            list.add(shortcut("card_" + id, name, "counter://card/" + id))
        }}
        try {{
            sm.dynamicShortcuts = list.take(sm.maxShortcutCountPerActivity)
        }} catch (e: Exception) {{
        }}
    }}

    private fun pin(id: String?, name: String?): Boolean {{
        if (Build.VERSION.SDK_INT < 26 || id == null) return false
        val sm = getSystemService(ShortcutManager::class.java) ?: return false
        if (!sm.isRequestPinShortcutSupported) return false
        return try {{
            sm.requestPinShortcut(shortcut("pin_" + id, (name ?: "Card").take(20), "counter://card/" + id), null)
        }} catch (e: Exception) {{
            false
        }}
    }}

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        val launch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "counter/launch")
        launchChannel = launch
        launch.setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "initial" -> {{
                    result.success(initialLink)
                    initialLink = null
                }}
                "takeFile" -> {{
                    result.success(pendingFile)
                    pendingFile = null
                }}
                "shortcuts" -> {{
                    setShortcuts(call.arguments as? List<*>)
                    result.success(null)
                }}
                "pin" -> result.success(pin(call.argument<String>("id"), call.argument<String>("name")))
                "open" -> {{
                    try {{
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url"))))
                        result.success(true)
                    }} catch (e: Exception) {{
                        result.success(false)
                    }}
                }}
                "widget" -> {{
                    CounterWidget.refresh(this)
                    result.success(null)
                }}
                "nfcCan" -> {{
                    val a = android.nfc.NfcAdapter.getDefaultAdapter(this)
                    val hce = packageManager.hasSystemFeature("android.hardware.nfc.hce")
                    result.success(if (a == null || !hce) "none" else if (!a.isEnabled) "off" else "on")
                }}
                "nfcShare" -> {{
                    nfcSharing = true
                    applyPayBlock()
                    CounterNfc.link = call.argument<String>("link")
                    CounterNfc.reset()
                    CounterNfc.onSent = {{ runOnUiThread {{ launchChannel?.invokeMethod("nfcSent", null) }} }}
                    result.success(null)
                }}
                "live" -> {{
                    CounterLive.start(this, call.argument<String>("id") ?: "", call.argument<String>("name") ?: "",
                        (call.argument<Number>("color") ?: 0).toInt(), call.argument<String>("where") ?: "",
                        call.argument<List<String>>("labels") ?: listOf(),
                        (call.argument<List<Number>>("times") ?: listOf()).map {{ it.toLong() }},
                        call.argument<String>("seats") ?: "", call.argument<String>("show") ?: "")
                    result.success(null)
                }}
                "buzz" -> {{
                    // real vibration, so taps can be felt even where the system's
                    // touch feedback is weak or off (Samsung)
                    try {{
                        val kind = call.arguments as? String ?: "tick"
                        val v = if (Build.VERSION.SDK_INT >= 31)
                            (getSystemService(android.os.VibratorManager::class.java)).defaultVibrator
                        else
                            @Suppress("DEPRECATION") getSystemService(android.os.Vibrator::class.java)
                        if (v != null && v.hasVibrator()) {{
                            if (Build.VERSION.SDK_INT >= 29) {{
                                val e = when (kind) {{
                                    "heavy" -> android.os.VibrationEffect.EFFECT_HEAVY_CLICK
                                    "click" -> android.os.VibrationEffect.EFFECT_CLICK
                                    else -> android.os.VibrationEffect.EFFECT_TICK
                                }}
                                v.vibrate(android.os.VibrationEffect.createPredefined(e))
                            }} else if (Build.VERSION.SDK_INT >= 26) {{
                                val ms = when (kind) {{ "heavy" -> 40L; "click" -> 20L; else -> 10L }}
                                v.vibrate(android.os.VibrationEffect.createOneShot(ms, android.os.VibrationEffect.DEFAULT_AMPLITUDE))
                            }}
                        }}
                    }} catch (e: Exception) {{ }}
                    result.success(null)
                }}
                "liveAllowed" -> {{
                    // can COUNTER's notifications become Live Updates on this phone?
                    val nm = getSystemService(android.app.NotificationManager::class.java)
                    result.success(if (Build.VERSION.SDK_INT >= 36) (if (nm.canPostPromotedNotifications()) "yes" else "no") else "old")
                }}
                "liveSettings" -> {{
                    try {{
                        val i = if (Build.VERSION.SDK_INT >= 36)
                            Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS")
                        else Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        i.putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                        startActivity(i)
                    }} catch (e: Exception) {{
                        startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName))
                    }}
                    result.success(null)
                }}
                "liveStop" -> {{
                    CounterLive.stop(this)
                    result.success(null)
                }}
                "nfcStop" -> {{
                    CounterNfc.link = null
                    nfcSharing = false
                    applyPayBlock()
                    result.success(null)
                }}
                "airplane" -> {{
                    result.success(android.provider.Settings.Global.getInt(
                        contentResolver, android.provider.Settings.Global.AIRPLANE_MODE_ON, 0) != 0)
                }}
                "payBlock" -> {{
                    payBlock = call.arguments as? Boolean ?: false
                    applyPayBlock()
                    result.success(null)
                }}
                "pdfPages" -> {{
                    // PDF pages as pictures, so the barcode reader can look at them
                    val bytes = call.arguments as? ByteArray
                    Thread {{
                        val out = ArrayList<ByteArray>()
                        try {{
                            val f = java.io.File(cacheDir, "import.pdf")
                            f.writeBytes(bytes ?: ByteArray(0))
                            val fd = android.os.ParcelFileDescriptor.open(f, android.os.ParcelFileDescriptor.MODE_READ_ONLY)
                            val r = android.graphics.pdf.PdfRenderer(fd)
                            for (n in 0 until minOf(r.pageCount, 6)) {{
                                val page = r.openPage(n)
                                val scale = 1600f / maxOf(page.width, 1)
                                val bmp = android.graphics.Bitmap.createBitmap(
                                    (page.width * scale).toInt().coerceAtLeast(1), (page.height * scale).toInt().coerceAtLeast(1),
                                    android.graphics.Bitmap.Config.ARGB_8888)
                                bmp.eraseColor(android.graphics.Color.WHITE)
                                page.render(bmp, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                page.close()
                                val s = java.io.ByteArrayOutputStream()
                                bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, s)
                                bmp.recycle()
                                out.add(s.toByteArray())
                            }}
                            r.close()
                            fd.close()
                            f.delete()
                        }} catch (e: Exception) {{ }}
                        runOnUiThread {{ result.success(out) }}
                    }}.start()
                }}
                else -> result.notImplemented()
            }}
        }}
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "counter/screen")
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "powerSave" -> {{
                        val pm = getSystemService(android.os.PowerManager::class.java)
                        result.success(pm?.isPowerSaveMode ?: false)
                    }}
                    "hiRefresh" -> {{
                        val on = call.argument<Boolean>("on") ?: false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                            val d = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay
                            val current = d?.mode
                            val best = if (!on) null else d?.supportedModes
                                ?.filter {{ current == null || (it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight) }}
                                ?.maxByOrNull {{ it.refreshRate }}
                            val lp = window.attributes
                            lp.preferredDisplayModeId = best?.modeId ?: 0
                            window.attributes = lp
                        }}
                        result.success(null)
                    }}
                    "counterMode" -> {{
                        val bright = call.argument<Boolean>("bright") ?: false
                        val awake = call.argument<Boolean>("awake") ?: false
                        val dim = call.argument<Boolean>("dim") ?: false
                        val level = call.argument<Double>("level")
                        val lp = window.attributes
                        lp.screenBrightness = when {{
                            level != null -> level.toFloat().coerceIn(0.01f, 1f)
                            dim -> 0.02f
                            bright -> 1f
                            else -> WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        }}
                        window.attributes = lp
                        if (awake) {{
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }} else {{
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }}
                        result.success(null)
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}
}}
"""

TILE = """package {pkg}

import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** Quick settings tile: one tap opens COUNTER straight into search. */
class CounterTile : TileService() {{
    override fun onStartListening() {{
        val t = qsTile ?: return
        t.state = Tile.STATE_INACTIVE
        t.label = "COUNTER"
        t.updateTile()
    }}

    override fun onClick() {{
        val i = Intent(Intent.ACTION_VIEW, Uri.parse("counter://search"), this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 34) {{
            val pi = PendingIntent.getActivity(this, 0, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            startActivityAndCollapse(pi)
        }} else {{
            @Suppress("DEPRECATION")
            startActivityAndCollapse(i)
        }}
    }}
}}
"""

WIDGET = """package {pkg}

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews

/** Home screen widget: the barcode of your pinned card, next ticket or most used card. */
class CounterWidget : AppWidgetProvider() {{
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {{
        ids.forEach {{ draw(context, mgr, it) }}
    }}

    companion object {{
        fun refresh(context: Context) {{
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, CounterWidget::class.java))
            ids.forEach {{ draw(context, mgr, it) }}
        }}

        fun draw(context: Context, mgr: AppWidgetManager, id: Int) {{
            val p = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val title = p.getString("flutter.widget_title", "COUNTER") ?: "COUNTER"
            val line = p.getString("flutter.widget_line", "TAP TO OPEN") ?: ""
            val cid = p.getString("flutter.widget_id", "") ?: ""
            val color = try {{
                p.getLong("flutter.widget_color", 0xFFE5484DL).toInt()
            }} catch (e: Exception) {{
                0xFFE5484DL.toInt()
            }}
            val v = RemoteViews(context.packageName, R.layout.counter_widget)
            v.setTextViewText(R.id.w_title, title)
            v.setTextViewText(R.id.w_line, line)
            v.setInt(R.id.w_bar, "setBackgroundColor", color)
            // the barcode, drawn by the app as a picture
            val path = p.getString("flutter.widget_code", "") ?: ""
            val bmp = if (path.isEmpty()) null else try {{ BitmapFactory.decodeFile(path) }} catch (e: Exception) {{ null }}
            if (bmp != null) {{
                v.setImageViewBitmap(R.id.w_code, bmp)
                v.setViewVisibility(R.id.w_code, View.VISIBLE)
            }} else {{
                v.setViewVisibility(R.id.w_code, View.GONE)
            }}
            val link = if (cid.isEmpty()) "counter://search" else "counter://card/" + cid
            val i = Intent(Intent.ACTION_VIEW, Uri.parse(link), context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val pi = PendingIntent.getActivity(context, id, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            v.setOnClickPendingIntent(R.id.w_root, pi)
            mgr.updateAppWidget(id, v)
        }}
    }}
}}
"""

NFC = """package PKG

import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/**
 * Tap phones to share a card. While the share sheet is open, this phone
 * answers like an NFC tag (NFC Forum Type 4) holding one link,
 * counter://shared/<the card>. The other phone reads it the way it reads any
 * tag and opens COUNTER. Nothing else is ever served, and nothing goes online.
 */
class CounterNfc : HostApduService() {
    companion object {
        @Volatile var link: String? = null
        // called (once per share) when the other phone has read all of it
        @Volatile var onSent: (() -> Unit)? = null
        @Volatile private var told = false
        fun reset() { told = false }
    }

    private var file = 0 // 1 = capability container, 2 = the link
    private val ok = byteArrayOf(0x90.toByte(), 0x00)
    private val nope = byteArrayOf(0x6A.toByte(), 0x82.toByte())

    private val cc = byteArrayOf(
        0x00, 0x0F, 0x20, 0x00, 0xFF.toByte(), 0x00, 0xFF.toByte(),
        0x04, 0x06, 0xE1.toByte(), 0x04, 0x7F, 0xFF.toByte(), 0x00, 0xFF.toByte()
    )

    private fun ndef(): ByteArray {
        val uri = (link ?: "").toByteArray(Charsets.UTF_8)
        val payload = byteArrayOf(0x00) + uri // 0x00: no prefix, the whole link follows
        val rec = if (payload.size < 256) {
            byteArrayOf(0xD1.toByte(), 0x01, payload.size.toByte(), 0x55) + payload
        } else {
            val n = payload.size
            byteArrayOf(0xC1.toByte(), 0x01, (n shr 24).toByte(), (n shr 16).toByte(), (n shr 8).toByte(), n.toByte(), 0x55) + payload
        }
        return byteArrayOf((rec.size shr 8).toByte(), rec.size.toByte()) + rec
    }

    override fun processCommandApdu(apdu: ByteArray, extras: Bundle?): ByteArray {
        if (link == null || apdu.size < 4) return nope
        val ins = apdu[1].toInt() and 0xFF
        val p1 = apdu[2].toInt() and 0xFF
        if (ins == 0xA4) {
            // SELECT: the NDEF app by its AID, or one of its two files by id
            if (p1 == 0x04) {
                file = 0
                return ok
            }
            if (apdu.size >= 7) {
                val id = ((apdu[5].toInt() and 0xFF) shl 8) or (apdu[6].toInt() and 0xFF)
                file = when (id) {
                    0xE103 -> 1
                    0xE104 -> 2
                    else -> 0
                }
                return if (file == 0) nope else ok
            }
            return nope
        }
        if (ins == 0xB0) {
            // READ BINARY: a slice of the selected file
            val data = when (file) {
                1 -> cc
                2 -> ndef()
                else -> return nope
            }
            val off = (p1 shl 8) or (apdu[3].toInt() and 0xFF)
            var len = if (apdu.size > 4) apdu[4].toInt() and 0xFF else 0
            if (len == 0) len = 256
            if (off >= data.size) return ok
            val end = minOf(data.size, off + len)
            // the last piece of the card itself has gone: it arrived
            if (file == 2 && end == data.size && data.size > 2 && !told) {
                told = true
                onSent?.invoke()
            }
            return data.copyOfRange(off, end) + ok
        }
        return nope
    }

    override fun onDeactivated(reason: Int) {
        file = 0
    }
}
"""

LIVE = """package PKG

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle

/**
 * A ticket's night as one ongoing notification: what's next and a countdown
 * to it, with a progress bar across the whole evening. Asks Android 16 to
 * promote it to a Live Update (status bar chip, lock screen, Samsung's Now
 * Bar where allowed). Wakes itself at each step to move on, and goes away
 * after the last one. All on the phone.
 */
class CounterLive : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        draw(context)
    }

    companion object {
        private const val CH = "counter_live"
        private const val NID = 4417
        private const val PREFS = "counter_live"

        fun start(ctx: Context, id: String, name: String, color: Int, where: String, labels: List<String>, times: List<Long>,
                  seats: String, show: String) {
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("id", id).putString("name", name).putInt("color", color).putString("where", where)
                .putString("seats", seats).putString("show", show)
                .putString("labels", labels.joinToString("\u0001")).putString("times", times.joinToString(","))
                .apply()
            draw(ctx)
        }

        fun stop(ctx: Context) {
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()
            (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NID)
            (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(wake(ctx))
        }

        private fun wake(ctx: Context): PendingIntent =
            PendingIntent.getBroadcast(ctx, NID, Intent(ctx, CounterLive::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        private fun blend(a: Int, b: Int, t: Float): Int {
            fun ch(x: Int, sh: Int) = (x shr sh) and 0xFF
            fun mix(sh: Int) = (ch(a, sh) + (ch(b, sh) - ch(a, sh)) * t).toInt()
            return (0xFF shl 24) or (mix(16) shl 16) or (mix(8) shl 8) or mix(0)
        }

        private fun hm(t: Long): String {
            val c = java.util.Calendar.getInstance().apply { timeInMillis = t }
            return String.format("%02d:%02d", c.get(java.util.Calendar.HOUR_OF_DAY), c.get(java.util.Calendar.MINUTE))
        }

        fun draw(ctx: Context) {
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val id = p.getString("id", null) ?: return
            val name = p.getString("name", "") ?: ""
            val where = p.getString("where", "") ?: ""
            val seats = p.getString("seats", "") ?: ""
            // what you chose to see: countdown, bar, venue, seats, lock screen, status chip
            val show = (p.getString("show", "countdown,bar,venue,seats,lock,chip") ?: "").split(",").toSet()
            val color = p.getInt("color", 0xFFE5484D.toInt())
            val labels = (p.getString("labels", "") ?: "").split("\u0001")
            val times = (p.getString("times", "") ?: "").split(",").mapNotNull { it.toLongOrNull() }
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val now = System.currentTimeMillis()
            if (times.isEmpty() || now >= times.last()) {
                stop(ctx)
                return
            }
            val next = times.indexOfFirst { it > now }
            if (Build.VERSION.SDK_INT >= 26) {
                nm.createNotificationChannel(NotificationChannel(CH, "Tickets, live", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    setSound(null, null)
                    enableVibration(false)
                    description = "A ticket counting down to the next step of your night"
                })
            }
            val open = PendingIntent.getActivity(ctx, NID,
                Intent(Intent.ACTION_VIEW, Uri.parse("counter://card/" + id), ctx, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            // the bar runs from two hours before you leave to the end of the night,
            // so it's already moving while you get ready
            val start = times.first() - 2 * 3600 * 1000L
            val stops = listOf(start) + times
            val total = (stops.last() - start).coerceAtLeast(1)
            fun pos(t: Long): Int = ((t - start).coerceIn(0, total) * 1000 / total).toInt()
            val done = pos(now)
            val label = labels.getOrElse(next) { "" }
            val after = if (next + 1 < times.size) labels.getOrElse(next + 1) { "" } + " " + hm(times[next + 1]) else ""
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, CH) else Notification.Builder(ctx)
            // short line: what's next and when. The rest goes in tidy lines when you expand it
            val head = label + " · " + hm(times[next])
            val detail = buildList {
                if (after.isNotBlank()) add("Then: " + after)
                if ("seats" in show && seats.isNotEmpty()) add("Seats: " + seats)
            }
            b.setSmallIcon(R.drawable.ic_counter_live)
                // a little space so the countdown doesn't sit right against the name
                .setContentTitle(name + "\u2003")
                .setContentText(head)
                .setSubText(if ("venue" in show && where.isNotEmpty()) where.substringBefore(" · ") else null)
                // plain dark card like a normal Samsung banner: dark grey, white C in a dark circle
                .setColor(0xFF2B2B2B.toInt())
                .setColorized(false)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen("countdown" in show)
                .setWhen(times[next])
                .setUsesChronometer("countdown" in show)
                .setContentIntent(open)
                .setCategory(Notification.CATEGORY_EVENT)
                .setVisibility(if ("lock" in show) Notification.VISIBILITY_PUBLIC else Notification.VISIBILITY_PRIVATE)
                .setTimeoutAfter(times.last() - now + 60000)
            if (Build.VERSION.SDK_INT >= 24) b.setChronometerCountDown(true)
            if (Build.VERSION.SDK_INT >= 36 && "bar" in show) {
                // Android 16 progress style: one segment per stretch of the night in the
                // ticket's colour, a dot at every step, and the C riding along the bar
                val seg = mutableListOf<Notification.ProgressStyle.Segment>()
                for (i in 1 until stops.size) {
                    val len = (pos(stops[i]) - pos(stops[i - 1])).coerceAtLeast(1)
                    val shade = if (i % 2 == 0) color else blend(color, 0xFFFFFFFF.toInt(), 0.35f)
                    seg.add(Notification.ProgressStyle.Segment(len).setColor(shade))
                }
                val pts = times.dropLast(1).map {
                    Notification.ProgressStyle.Point(pos(it).coerceIn(1, 999)).setColor(0xFFFFFFFF.toInt())
                }
                // expanded, the text shows each detail on its own line
                if (detail.isNotEmpty()) b.setContentText((listOf(head) + detail).joinToString("\\n"))
                b.setStyle(
                    Notification.ProgressStyle()
                        .setStyledByProgress(true)
                        .setProgressSegments(seg)
                        .setProgressPoints(pts)
                        .setProgress(done)
                        .setProgressTrackerIcon(Icon.createWithResource(ctx, R.drawable.ic_counter_live))
                )
            } else {
                if ("bar" in show) b.setProgress(1000, done, false)
                if (detail.isNotEmpty()) b.setStyle(Notification.BigTextStyle().bigText((listOf(head) + detail).joinToString("\\n")))
            }
            // Android 16: ask to be a Live Update (status bar chip, lock screen, Samsung's
            // Live notifications), with the next time in the chip
            if (Build.VERSION.SDK_INT >= 36) {
                b.setRequestPromotedOngoing(true)
                if ("chip" in show) b.setShortCriticalText(hm(times[next]))
            } else {
                b.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
            }
            try {
                nm.notify(NID, b.build())
            } catch (e: SecurityException) {
                return
            }
            // wake at the next step to move on
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val at = times[next] + 1000
            if (Build.VERSION.SDK_INT >= 23) am.setAndAllowWhileIdle(AlarmManager.RTC, at, wake(ctx))
            else am.set(AlarmManager.RTC, at, wake(ctx))
        }
    }
}
"""

RES = {
    "layout/counter_widget.xml": """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/w_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:background="@drawable/counter_widget_bg"
    android:padding="12dp">
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal">
        <FrameLayout
            android:id="@+id/w_bar"
            android:layout_width="6dp"
            android:layout_height="match_parent"
            android:background="#E5484D" />
        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:orientation="vertical"
            android:paddingStart="12dp">
            <TextView
                android:id="@+id/w_line"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:fontFamily="monospace"
                android:maxLines="1"
                android:textColor="#9C988F"
                android:textSize="11sp" />
            <TextView
                android:id="@+id/w_title"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:maxLines="1"
                android:textColor="#ECE8DF"
                android:textSize="18sp"
                android:textStyle="bold" />
        </LinearLayout>
    </LinearLayout>
    <ImageView
        android:id="@+id/w_code"
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:layout_marginTop="8dp"
        android:adjustViewBounds="true"
        android:background="@drawable/counter_widget_code_bg"
        android:contentDescription="Barcode"
        android:scaleType="fitCenter"
        android:visibility="gone" />
</LinearLayout>
""",
    "drawable/counter_widget_code_bg.xml": """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#FFFFFF" />
    <corners android:radius="12dp" />
</shape>
""",
    "drawable/counter_widget_bg.xml": """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#000000" />
    <corners android:radius="20dp" />
    <stroke android:width="1dp" android:color="#2A2733" />
</shape>
""",
    "drawable/ic_counter_tile.xml": """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="12" android:viewportHeight="12">
    <path android:fillColor="#FFFFFFFF"
        android:pathData="M4,1h4v1h2v1h-2v-1h-4v1h-1v1h-1v4h1v1h1v1h4v-1h2v1h-2v1h-4v-1h-2v-1h-1v-1h-1v-4h1v-1h1v-1h2z" />
</vector>
""",
    "drawable/ic_counter_live.xml": """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M6,2h2v2h-2zM8,2h2v2h-2zM10,2h2v2h-2zM12,2h2v2h-2zM14,2h2v2h-2zM16,2h2v2h-2zM4,4h2v2h-2zM6,4h2v2h-2zM8,4h2v2h-2zM10,4h2v2h-2zM12,4h2v2h-2zM14,4h2v2h-2zM16,4h2v2h-2zM18,4h2v2h-2zM2,6h2v2h-2zM4,6h2v2h-2zM6,6h2v2h-2zM16,6h2v2h-2zM18,6h2v2h-2zM20,6h2v2h-2zM2,8h2v2h-2zM4,8h2v2h-2zM2,10h2v2h-2zM4,10h2v2h-2zM2,12h2v2h-2zM4,12h2v2h-2zM2,14h2v2h-2zM4,14h2v2h-2zM2,16h2v2h-2zM4,16h2v2h-2zM6,16h2v2h-2zM16,16h2v2h-2zM18,16h2v2h-2zM20,16h2v2h-2zM4,18h2v2h-2zM6,18h2v2h-2zM8,18h2v2h-2zM10,18h2v2h-2zM12,18h2v2h-2zM14,18h2v2h-2zM16,18h2v2h-2zM18,18h2v2h-2zM6,20h2v2h-2zM8,20h2v2h-2zM10,20h2v2h-2zM12,20h2v2h-2zM14,20h2v2h-2zM16,20h2v2h-2z" />
</vector>
""",
    "xml/counter_nfc.xml": """<?xml version="1.0" encoding="utf-8"?>
<host-apdu-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/counter_nfc"
    android:requireDeviceUnlock="false">
    <aid-group android:category="other" android:description="@string/counter_nfc">
        <aid-filter android:name="D2760000850101" />
    </aid-group>
</host-apdu-service>
""",
    "values/counter_strings.xml": """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="counter_nfc">COUNTER card sharing</string>
</resources>
""",
    "xml/counter_widget_info.xml": """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="250dp"
    android:minHeight="110dp"
    android:targetCellWidth="4"
    android:targetCellHeight="2"
    android:updatePeriodMillis="1800000"
    android:initialLayout="@layout/counter_widget"
    android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen" />
""",
}


LINT_OFF = """
// COUNTER: skip the release lint pass. It crashes inside a plugin's Java docs
// (image_picker_android) and isn't needed to build the APK.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
}
"""


def patch_root_gradle():
    for name in ("build.gradle.kts", "build.gradle"):
        path = os.path.join(ANDROID, name)
        if not os.path.exists(path):
            continue
        s = open(path, encoding="utf-8").read()
        if "lintVital" not in s:
            s += LINT_OFF
        open(path, "w", encoding="utf-8").write(s)
        print("root gradle patched:", name)


def patch_activity():
    files = glob.glob(os.path.join(ANDROID, "app", "src", "main", "kotlin", "**", "MainActivity.kt"), recursive=True)
    if not files:
        raise SystemExit("MainActivity.kt not found")
    path = files[0]
    pkg = re.search(r"^package\s+([\w.]+)", open(path, encoding="utf-8").read(), re.M).group(1)
    open(path, "w", encoding="utf-8").write(MAIN_ACTIVITY.format(pkg=pkg))
    folder = os.path.dirname(path)
    open(os.path.join(folder, "CounterTile.kt"), "w", encoding="utf-8").write(TILE.format(pkg=pkg))
    open(os.path.join(folder, "CounterWidget.kt"), "w", encoding="utf-8").write(WIDGET.format(pkg=pkg))
    open(os.path.join(folder, "CounterNfc.kt"), "w", encoding="utf-8").write(NFC.replace("PKG", pkg))
    open(os.path.join(folder, "CounterLive.kt"), "w", encoding="utf-8").write(LIVE.replace("PKG", pkg))
    res = os.path.join(ANDROID, "app", "src", "main", "res")
    for rel, body in RES.items():
        target = os.path.join(res, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        open(target, "w", encoding="utf-8").write(body)
    print("MainActivity, tile, widget written:", pkg)


ICON = [
    "............",
    "....####....",
    "..##....##..",
    "..#......#..",
    ".#..........",
    ".#..........",
    ".#..........",
    ".#..........",
    "..#......#..",
    "..##....##..",
    "....####....",
    "............",
]


def png(size):
    bg = (0xE5, 0x48, 0x4D)
    fg = (0xFF, 0xFF, 0xFF)
    pad = size // 6
    cell = (size - 2 * pad) / 12.0
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            gx = int((x - pad) // cell) if x >= pad else -1
            gy = int((y - pad) // cell) if y >= pad else -1
            on = 0 <= gx < 12 and 0 <= gy < 12 and ICON[gy][gx] == "#"
            row.extend(fg if on else bg)
        rows.append(bytes(row))
    raw = zlib.compress(b"".join(rows), 9)

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", raw)
        + chunk(b"IEND", b"")
    )


def patch_icon():
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    res = os.path.join(ANDROID, "app", "src", "main", "res")
    for d, px in sizes.items():
        folder = os.path.join(res, "mipmap-" + d)
        os.makedirs(folder, exist_ok=True)
        open(os.path.join(folder, "ic_launcher.png"), "wb").write(png(px))
    # Adaptive icon (Android 8+): red background + the pixel C as a vector. The
    # phone then shapes it the same everywhere, so the lock screen shows the
    # rounded icon too instead of a sharp square.
    cell = 4.0
    off = (108 - 12 * cell) / 2
    path = ""
    for y, row in enumerate(ICON):
        for x, ch in enumerate(row):
            if ch == "#":
                path += "M%g,%gh%gv%gh-%gz" % (off + x * cell, off + y * cell, cell, cell, cell)
    vec = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android" '
        'android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">\n'
        '    <path android:fillColor="#FFFFFFFF" android:pathData="' + path + '" />\n'
        "</vector>\n"
    )
    drawable = os.path.join(res, "drawable")
    os.makedirs(drawable, exist_ok=True)
    open(os.path.join(drawable, "ic_launcher_fg.xml"), "w").write(vec)
    values = os.path.join(res, "values")
    os.makedirs(values, exist_ok=True)
    open(os.path.join(values, "ic_launcher_bg.xml"), "w").write(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_bg">#FFE5484D</color>\n</resources>\n'
    )
    anydpi = os.path.join(res, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    open(os.path.join(anydpi, "ic_launcher.xml"), "w").write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_bg" />\n'
        '    <foreground android:drawable="@drawable/ic_launcher_fg" />\n'
        '    <monochrome android:drawable="@drawable/ic_launcher_fg" />\n'
        "</adaptive-icon>\n"
    )
    print("icons written")


if __name__ == "__main__":
    patch_manifest()
    patch_gradle()
    patch_root_gradle()
    patch_activity()
    patch_icon()
