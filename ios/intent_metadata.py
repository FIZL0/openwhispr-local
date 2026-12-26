#!/usr/bin/env python3
"""Lists EndMeetingIntent (Sources/LiveActivity/EndMeetingIntent.swift) the way iOS looks intents up, or the End button
of the Live Activity would do nothing: intent_metadata.py MODULE BUNDLE writes BUNDLE/Metadata.appintents.

Xcode's appintentsmetadataprocessor makes these files, and it only runs on a Mac. This one knows just this one intent.
MODULE is the Swift module it is compiled in: the app and the extension each have their own."""
import json
import os
import sys

NAME, TITLE = "EndMeetingIntent", "End meeting"
XCODE = "27B52"  # whose files these follow: the Xcode of the iOS 27.1 SDK

module, bundle = sys.argv[1:]
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "Sources/LiveActivity/EndMeetingIntent.swift")) as f:
    source = f.read()
if f"struct {NAME}: LiveActivityIntent" not in source or f'"{TITLE}"' not in source or "@Parameter" in source:
    sys.exit("ios build: EndMeetingIntent.swift changed: change intent_metadata.py with it")

mangled = f"{len(module)}{module}{len(NAME)}{NAME}V"
action = {
    "assistantDefinedSchemaTraits": [], "assistantDefinedSchemas": [], "authenticationPolicy": 0,
    "availabilityAnnotations": {"LNPlatformNameWildcard": {"introducedVersion": "*"}},
    "effectiveBundleIdentifiers": [], "fullyQualifiedTypeName": f"{module}.{NAME}", "identifier": NAME,
    "isAuthPolExplicit": False, "isDiscoverable": False, "mangledTypeName": mangled,
    "mangledTypeNameByBundleIdentifier": {}, "mangledTypeNameByBundleIdentifierV2": {}, "mangledTypeNameV2": mangled,
    "openAppWhenRun": False, "outputFlags": 0, "parameters": [], "presentationStyle": 0, "requiredCapabilities": [],
    "supportedModes": 1, "systemProtocolMetadata": [], "systemProtocolMetadataV2": [], "systemProtocols": [],
    "title": {"alternatives": [], "key": TITLE}, "typeSpecificMetadata": [],
    "visibilityMetadata": {"assistantOnly": False, "isDiscoverable": False},
}
data = {
    "actions": {NAME: action}, "assistantEntities": [], "assistantIntentNegativePhrases": [], "assistantIntents": [],
    "autoShortcuts": [], "entities": {}, "enums": [], "generator": {"name": "xcode-tools", "version": XCODE},
    "negativePhrases": [], "queries": {}, "shortcutTileColor": 14, "version": 1,
}
out = os.path.join(bundle, "Metadata.appintents")
os.makedirs(out, exist_ok=True)
for name, content in (("extract.actionsdata", data), ("version.json", {"toolsVersion": XCODE, "version": "3.0"})):
    with open(os.path.join(out, name), "w") as f:
        json.dump(content, f, indent=2, sort_keys=True)
