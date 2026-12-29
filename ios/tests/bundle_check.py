#!/usr/bin/env python3
"""The app's, the keyboard's and the Live Activity's Info.plist and entitlements (ios/Bundle) parse and say what the spec needs:
the keyboard is a keyboard-service appex that asks for Full Access, its bundle id sits under the app's, and both
declare the same App Group, and the Live Activity is a widget extension under the app. Run from ios/ (ios/check.sh does)."""
import plistlib
import re
import sys

def load(path):
    with open(path, "rb") as f:
        return plistlib.load(f)

errors = []
def need(cond, what):
    if not cond:
        errors.append(what)

app = load("Bundle/App-Info.plist")
kb = load("Bundle/Keyboard-Info.plist")
la = load("Bundle/Activity-Info.plist")
fk = load("Bundle/FullKeyboard-Info.plist")
app_ents = load("Bundle/App.entitlements")
kb_ents = load("Bundle/Keyboard.entitlements")

need(app.get("CFBundleIdentifier") == "com.ryha.openwhisprlocal", "app bundle id is com.ryha.openwhisprlocal")
need(kb.get("CFBundleIdentifier") == app.get("CFBundleIdentifier", "") + ".keyboard",
     "keyboard bundle id is the app's + .keyboard")
need(app.get("CFBundlePackageType") == "APPL", "app package type APPL")
need(kb.get("CFBundlePackageType") == "XPC!", "keyboard package type XPC!")
ext = kb.get("NSExtension", {})
need(ext.get("NSExtensionPointIdentifier") == "com.apple.keyboard-service", "keyboard extension point")
need(bool(ext.get("NSExtensionPrincipalClass")), "keyboard principal class")
need(ext.get("NSExtensionAttributes", {}).get("RequestsOpenAccess") is True, "keyboard RequestsOpenAccess = true")
need(la.get("CFBundleIdentifier") == app.get("CFBundleIdentifier", "") + ".activity",
     "Live Activity bundle id is the app's + .activity")
need(la.get("CFBundlePackageType") == "XPC!", "Live Activity package type XPC!")
need(la.get("NSExtension", {}).get("NSExtensionPointIdentifier") == "com.apple.widgetkit-extension",
     "Live Activity extension point")
need(fk.get("CFBundlePackageType") == "FMWK" and fk.get("CFBundleExecutable") == "FullKeyboard", "full keyboard is a framework")
need(app.get("NSSupportsLiveActivities") is True, "app may show Live Activities")
for name, p in (("app", app), ("keyboard", kb), ("Live Activity", la), ("full keyboard", fk)):
    need(p.get("MinimumOSVersion") == "@MIN@", f"{name} MinimumOSVersion is filled in by build.sh")
    need(p.get("CFBundleShortVersionString") == "@VERSION@", f"{name} version is filled in by build.sh")
group = "com.apple.security.application-groups"
need(app_ents.get(group) == ["@APP_GROUP@"], "app declares the App Group")
need(kb_ents.get(group) == ["@APP_GROUP@"], "keyboard declares the App Group")
need("audio" in app.get("UIBackgroundModes", []), "app records in the background")
need(bool(app.get("NSMicrophoneUsageDescription")), "app says why it uses the microphone")
for key in ("NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"):
    need(bool(kb.get(key)), f"keyboard has {key}: without the first one it cannot record")
need(bool(app.get("NSLocalNetworkUsageDescription")), "app says why it uses the local network")
need(app.get("NSAppTransportSecurity", {}).get("NSAllowsArbitraryLoads") is True, "app may reach an http server")
with open("Sources/Core/SessionLink.swift") as f:
    link = re.search(r'URL\(string: "(\w+)://', f.read())
need(link and [link[1]] in [t.get("CFBundleURLSchemes") for t in app.get("CFBundleURLTypes", [])],
     "app opens the link in Sources/Core/SessionLink.swift")
need(all("OWLTestBuild" not in p for p in (app, kb, la)), "no test options outside build.sh --device")
need("OpenWhispr Local" == app.get("CFBundleDisplayName"), "app display name OpenWhispr Local")

if errors:
    print("ios bundle check: FAILED\n  " + "\n  ".join(errors), file=sys.stderr)
    sys.exit(1)
print("ios bundle check ok")
