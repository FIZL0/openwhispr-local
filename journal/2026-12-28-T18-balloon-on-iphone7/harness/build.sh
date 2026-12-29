#!/bin/bash
# Build the test app and its keyboard for iOS 15 into OUT: harness/build.sh OUT
# Needs IOS_SDK, SWIFT_TOOLCHAIN and ld64.lld, as ios/build.sh does, and what that build left in ios/build
# (its resource and libshim folders). Signed on the phone (README.md).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
ios=$(cd "$here/../../../ios" && pwd)
out=$1
target=arm64-apple-ios15.0
lld=$(rustc --print sysroot)/lib/rustlib/x86_64-unknown-linux-gnu/bin/gcc-ld/ld64.lld
export LD_LIBRARY_PATH=$ios/build/libshim
app=$out/OWLBalloon.app
appex=$app/PlugIns/OWLBalloonKeyboard.appex
mkdir -p "$appex" "$out/modules"
swift=("$SWIFT_TOOLCHAIN/usr/bin/swiftc" -parse-as-library -runtime-compatibility-version none -O -wmo -swift-version 5 -target $target -sdk "$IOS_SDK"
  -resource-dir "$ios/build/resource" -I "$ios/build/resource/shims" -module-cache-path "$out/modules"
  -Xcc -Wno-nullability-completeness -Xcc -Wno-nullability-inferred-on-nested-type)
link=(clang -target $target -isysroot "$IOS_SDK" -fuse-ld=lld --ld-path="$lld" -L "$IOS_SDK/usr/lib/swift"
  -Wl,-rpath,/usr/lib/swift -Wl,-dead_strip -Wl,-adhoc_codesign)
clang -target $target -isysroot "$IOS_SDK" -O2 -c "$ios/Sources/Shared/availability.c" -o "$out/availability.o"
"${swift[@]}" -module-name OWLBalloon -c "$here/App.swift" -o "$out/app.o"
"${link[@]}" "$out/app.o" "$out/availability.o" -lobjc -o "$app/OWLBalloon"
"${swift[@]}" -application-extension -module-name OWLBalloonKeyboard \
  -c "$here/Keyboard.swift" "$ios/Sources/Keyboard/KeyboardKey.swift" -o "$out/kb.o"
"${link[@]}" -fapplication-extension -e _NSExtensionMain "$out/kb.o" "$out/availability.o" -lobjc \
  -o "$appex/OWLBalloonKeyboard"
plist() {  # plist FILE NAME ID TYPE EXTRA
  cat > "$1" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$2</string>
<key>CFBundleIdentifier</key><string>$3</string>
<key>CFBundleName</key><string>$2</string>
<key>CFBundleDisplayName</key><string>OWL balloon</string>
<key>CFBundlePackageType</key><string>$4</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
<key>MinimumOSVersion</key><string>15.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
$5
</dict></plist>
P
}
plist "$app/Info.plist" OWLBalloon com.ryha.owlballoon APPL "<key>UILaunchScreen</key><dict/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>owlballoon</string></array></dict></array>"
plist "$appex/Info.plist" OWLBalloonKeyboard com.ryha.owlballoon.keyboard 'XPC!' "<key>NSExtension</key><dict>
<key>NSExtensionPointIdentifier</key><string>com.apple.keyboard-service</string>
<key>NSExtensionPrincipalClass</key><string>KeyboardViewController</string>
<key>NSExtensionAttributes</key><dict><key>IsASCIICapable</key><false/><key>PrefersRightToLeft</key><false/>
<key>PrimaryLanguage</key><string>en-US</string><key>RequestsOpenAccess</key><false/></dict></dict>"
for id in com.ryha.owlballoon com.ryha.owlballoon.keyboard; do
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>application-identifier</key><string>OWLTEST001.%s</string><key>com.apple.developer.team-identifier</key><string>OWLTEST001</string></dict></plist>\n' $id > "$out/$id.xml"
done
echo "$app"
