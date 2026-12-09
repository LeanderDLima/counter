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
    if "android.permission.CAMERA" not in s:
        s = s.replace("<application", perms + "    <application", 1)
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
        open(path, "w", encoding="utf-8").write(s)
        print("gradle patched:", name)


MAIN_ACTIVITY = """package {pkg}

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {{
    override fun onCreate(savedInstanceState: Bundle?) {{
        super.onCreate(savedInstanceState)
        // Ask for the screen's fastest refresh rate (120 Hz on most flagships).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
            val d = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay
            val current = d?.mode
            val best = d?.supportedModes
                ?.filter {{ current == null || (it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight) }}
                ?.maxByOrNull {{ it.refreshRate }}
            if (best != null) {{
                val lp = window.attributes
                lp.preferredDisplayModeId = best.modeId
                window.attributes = lp
            }}
        }}
    }}

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "counter/screen")
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "counterMode" -> {{
                        val bright = call.argument<Boolean>("bright") ?: false
                        val awake = call.argument<Boolean>("awake") ?: false
                        val dim = call.argument<Boolean>("dim") ?: false
                        val lp = window.attributes
                        lp.screenBrightness = when {{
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
    print("MainActivity written:", pkg)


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
    print("icons written")


if __name__ == "__main__":
    patch_manifest()
    patch_gradle()
    patch_root_gradle()
    patch_activity()
    patch_icon()
