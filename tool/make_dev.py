"""Turns the generated Android project into COUNTER DEV: a separate app id
and name, so it installs next to the real COUNTER and never shares its data."""
import os
import re

ANDROID = os.path.join(os.path.dirname(__file__), "..", "android")

for name in ("build.gradle.kts", "build.gradle"):
    path = os.path.join(ANDROID, "app", name)
    if not os.path.exists(path):
        continue
    s = open(path, encoding="utf-8").read()
    s = re.sub(r'applicationId\s*=\s*"com\.leander\.counter"', 'applicationId = "com.leander.counter.dev"', s)
    s = re.sub(r'applicationId\s+"com\.leander\.counter"', 'applicationId "com.leander.counter.dev"', s)
    open(path, "w", encoding="utf-8").write(s)
    print("app id set to com.leander.counter.dev in", name)

manifest = os.path.join(ANDROID, "app", "src", "main", "AndroidManifest.xml")
s = open(manifest, encoding="utf-8").read()
s = s.replace('android:label="COUNTER"', 'android:label="COUNTER DEV"', 1)
# its own link scheme, so taps on counter:// links go to the real app
s = s.replace('android:scheme="counter"', 'android:scheme="counterdev"')
open(manifest, "w", encoding="utf-8").write(s)
print("label set to COUNTER DEV")
