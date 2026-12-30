#!/usr/bin/env bash
# Build OpenWhispr Local (app, keyboard extension and Live Activity extension) on Linux, no Mac or Xcode, the way ~/repos/comeover/ios/build.sh
# does: a swift.org toolchain + an iPhoneOS.sdk + rustup's ld64.lld, arm64, iOS 17+.
#
#   ios/build.sh --unsigned  compile, link, bundle -> ios/build/OpenWhisprLocal-unsigned.ipa (ad hoc signed, with the
#                            entitlements declared, for AltStore/SideStore to sign on the phone)
#   ios/build.sh --compile   compile and link only (ios/check.sh)
#   ios/build.sh --probe     exit 0 when the toolchain is all there, else say what's missing and exit 3
#   ios/build.sh             the same as --unsigned
#   ios/build.sh --device    a test build signed for the test iPhone -> ios/build/OpenWhisprLocal-device.ipa
#                            (tools/device-test.sh; docs/device-testing.md says how the signing works)
#
# Needs:
#   SWIFT_TOOLCHAIN  a swift.org Linux toolchain whose Swift matches the SDK's (6.4.x for the iOS 27.1 SDK)
#   IOS_SDK          iPhoneOS.sdk pulled from an Xcode .xip (~/repos/iFizBox/tools/ios-sdk.sh makes one)
#   LD64_LLD         an ld64.lld (default: rustup's gcc-ld/ld64.lld, else ld64.lld on PATH)
#   RCODESIGN        rcodesign, to embed the entitlements (default: rcodesign on PATH, else ~/.cargo/bin/rcodesign)
#   clang, curl, patch, unzip, zip, sha256sum
# For --device:
#   OWL_SIGN_DIR     a folder with cert.pem, key.pem and app.mobileprovision, a profile with an App Group in it
#                    (default ~/.local/share/ifizbox-rig/sign)
#   ZSIGN            zsign (default ~/.local/share/ifizbox-rig/zsign)
#   OWL_TEST_WAV     a wav to bundle as test-input.wav, for the test input option (Sources/Shared/TestInput.swift)
# Dependencies, pinned below and checked by sha256, are downloaded once into OWL_DEPS_CACHE
# (default ~/.cache/openwhispr-local): the source of FluidAudio, of llama.cpp and of Hex.
# The first two are compiled here once.
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:---unsigned}
case $mode in --unsigned|--device|--compile|--probe) ;; *) echo "usage: build.sh [--unsigned|--device|--compile|--probe]" >&2; exit 2 ;; esac

# FluidAudio 0.18.5: the revision upstream OpenWhispr pins and patches for Ribbon 1 (ensure-patched-fluidaudio.js).
fa_rev=84f3724aa6fd7b53cb90360270acdf0276665fb4
fa_sha=025ace2cc33b7d7acd6f48f0edabd8cd811d9034b85024171abefdb7c2d1672b
# llama.cpp b13714 (2026-12-25): has the qwen35 architecture (Text Edit 2B). Built from source by llama.sh, which says why.
llama_tag=b13714
llama_sha=ab24b12e4cca98d8485866795ec2ac1db3b27a04617ef406c43de5931e7f877d
# Hex for iPhone (2026-12-28): the keys of the full keyboard and their word lists. hex-files.txt names the files.
hex_rev=d4d2827f8abb8fa1f05e29cb8f1c6583a49a2aa5
hex_sha=2e0be4067c96fd3848cac40eab6cc4962b480e638fcc64bcfa807c75b7a7e0ee

missing=()
tc=${SWIFT_TOOLCHAIN:-}
if [ -z "$tc" ] && command -v swiftc >/dev/null; then tc=$(dirname "$(dirname "$(dirname "$(readlink -f "$(command -v swiftc)")")")"); fi
swiftc=$tc/usr/bin/swiftc
[ -n "$tc" ] && [ -x "$swiftc" ] || missing+=("swiftc (set SWIFT_TOOLCHAIN to a swift.org 6.4.x toolchain)")
sdk=${IOS_SDK:-}
if [ -z "$sdk" ]; then missing+=("IOS_SDK (an iPhoneOS.sdk: ~/repos/iFizBox/tools/ios-sdk.sh Xcode_<version>.xip)")
elif [ ! -d "$sdk" ]; then missing+=("IOS_SDK=$sdk (not a directory)"); fi
lld=${LD64_LLD:-$(rustc --print sysroot 2>/dev/null || true)/lib/rustlib/x86_64-unknown-linux-gnu/bin/gcc-ld/ld64.lld}
[ -x "$lld" ] || lld=$(command -v ld64.lld || true)
[ -n "$lld" ] || missing+=("ld64.lld (rustup's, or set LD64_LLD)")
rcodesign=${RCODESIGN:-$(command -v rcodesign || echo "$HOME/.cargo/bin/rcodesign")}
[ -x "$rcodesign" ] || missing+=("rcodesign (cargo install apple-codesign, or set RCODESIGN)")
for t in clang clang++ curl patch unzip zip sha256sum; do command -v $t >/dev/null || missing+=("$t"); done
if [ ${#missing[@]} -gt 0 ]; then
  printf 'ios build: missing %s\n' "${missing[@]}" >&2
  exit 3
fi
[ "$mode" = --probe ] && exit 0

name=OpenWhisprLocal bundle_id=com.ryha.openwhisprlocal
kb_name=OpenWhisprLocalKeyboard kb_bundle_id=$bundle_id.keyboard
la_name=OpenWhisprLocalActivity
app_group=group.$bundle_id
min=17.0 target=arm64-apple-ios17.0
build=$(git rev-list --count HEAD 2>/dev/null || echo 1)
version="$(cat VERSION).$build"  # VERSION holds major.minor; every build gets its own
out=build
mkdir -p "$out"
# Clang's module cache records its absolute path: one made in another worktree fails. Start it again then.
if [ -d "$out/modules" ] && [ "$(cat "$out/modules/.path" 2>/dev/null)" != "$PWD/$out/modules" ]; then rm -rf "$out/modules"; fi
mkdir -p "$out/modules" && printf '%s' "$PWD/$out/modules" > "$out/modules/.path"
# The ubuntu24.04 toolchain wants libncurses.so.6; Arch ships only the wide one.
if [[ "$(ldd "$swiftc" 2>/dev/null || true)" == *'libncurses.so.6 => not found'* ]]; then
  mkdir -p "$out/libshim" && ln -sf /usr/lib/libncursesw.so.6 "$out/libshim/libncurses.so.6"
  export LD_LIBRARY_PATH=$PWD/$out/libshim${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
fi
# A resource dir with only SwiftShims and clang's headers: the toolchain's own (Linux) one brings Glibc-flavoured
# CoreFoundation/dispatch module maps that clash with the SDK's.
rd=$out/resource
mkdir -p "$rd"
rm -rf "$rd/shims" && cp -r "$tc/usr/lib/swift/shims" "$rd/shims"
ln -sfn "$tc/usr/lib/swift/clang" "$rd/clang"

# --- dependencies -------------------------------------------------------------------------------------------------
cache=${OWL_DEPS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/openwhispr-local}
mkdir -p "$cache"
fetch() {  # fetch URL FILE SHA256: download once into the cache, refuse a file whose hash is not the pinned one
  local url=$1 file=$cache/$2 sha=$3
  if [ ! -f "$file" ] || [ "$(sha256sum "$file" | cut -d' ' -f1)" != "$sha" ]; then
    curl -fsSL --retry 3 -o "$file.part" "$url"
    local got; got=$(sha256sum "$file.part" | cut -d' ' -f1)
    if [ "$got" != "$sha" ]; then echo "ios build: $url has sha256 $got, not the pinned $sha" >&2; exit 1; fi
    mv "$file.part" "$file"
  fi
  printf '%s' "$file"
}
deps=$out/deps
mkdir -p "$deps"
fa_tar=$(fetch "https://github.com/FluidInference/FluidAudio/archive/$fa_rev.tar.gz" "FluidAudio-$fa_rev.tar.gz" "$fa_sha")
fa=$deps/FluidAudio-$fa_rev
patches=$(cat patches/fluidaudio-*.patch | sha256sum | cut -d' ' -f1)
if [ "$(cat "$fa/.owl-patched" 2>/dev/null)" != "$patches" ]; then
  rm -rf "$fa"
  tar -xzf "$fa_tar" -C "$deps"
  for p in patches/fluidaudio-*.patch; do patch -s -p1 -d "$fa" < "$p"; done
  printf '%s' "$patches" > "$fa/.owl-patched"
fi
llama_tar=$(fetch "https://github.com/ggml-org/llama.cpp/archive/refs/tags/$llama_tag.tar.gz" "llama.cpp-$llama_tag.tar.gz" \
  "$llama_sha")
# llama.framework and one framework for each kind of CPU (llama.sh), kept in the cache like FluidAudio below.
llama_key=$(printf '%s\n' "$llama_tag" "$(cat llama.sh Sources/Shared/availability.c)" "$(clang --version | head -1)" \
  "$(basename "$sdk")" | sha256sum | cut -c1-16)
llama=$cache/llama-$llama_key
if [ ! -d "$llama" ]; then
  tmp=$llama.tmp.$$
  rm -rf "$tmp"
  [ -d "$deps/llama.cpp-$llama_tag" ] || tar -xzf "$llama_tar" -C "$deps"
  ./llama.sh "$deps/llama.cpp-$llama_tag" "$tmp" "$sdk" "$lld"
  # Another worktree may have finished the same build meanwhile: keep the first.
  mv -T "$tmp" "$llama" 2>/dev/null || rm -rf "$tmp"
fi

# The full keyboard's keys and word lists: Hex's files (hex-files.txt), patched and with our own beside them.
hex_tar=$(fetch "https://github.com/anomalyco/hex/archive/$hex_rev.tar.gz" "hex-$hex_rev.tar.gz" "$hex_sha")
hex=$deps/hex-$hex_rev
mapfile -t hex_files < <(grep -v '^#' hex-files.txt)
# Each language has its own files; the keys map only the ones of the language in use (KeysLanguages.swift). Hex has emoji
# names in four of the languages: the others search in English.
hex_words=(ios/HEXKeyboard/TypingModel/{en.{hextm,hxkg,names,spellings,valid},de.{hextm,capitals},es.hextm}
  ios/HEXKeyboard/TypingModel/{fr.{hextm,capitals,valid},it.{hextm,capitals,valid},nb.{hextm,valid}}
  ios/HEXKeyboard/TypingModel/{pl.{hextm,capitals,validb},pt.{hextm,capitals,valid}}
  ios/HEXShared/FullKeyboard/never-suggest.tsv ios/HEXShared/FullKeyboard/Emoji/emoji-index-{en,de,es,nb}.txt)
hex_patches=$({ cat patches/hex-*.patch hex-files.txt; echo "${hex_words[@]}"; } | sha256sum | cut -d' ' -f1)
if [ "$(cat "$hex/.owl-patched" 2>/dev/null)" != "$hex_patches" ]; then
  rm -rf "$hex"
  tar -xzf "$hex_tar" -C "$deps" "${hex_files[@]/#/hex-$hex_rev/}" "${hex_words[@]/#/hex-$hex_rev/}"
  for p in patches/hex-*.patch; do patch -s -p1 -d "$hex" < "$p"; done
  printf '%s' "$hex_patches" > "$hex/.owl-patched"
fi

swift_flags=(-parse-as-library -O -wmo -target "$target" -sdk "$sdk" -resource-dir "$rd" -I "$rd/shims"
  -module-cache-path "$out/modules" -Xcc -Wno-nullability-completeness -Xcc -Wno-nullability-inferred-on-nested-type)
c_flags=(-target "$target" -isysroot "$sdk" -O2)
fa_cmods=(-Xcc -fmodule-map-file="$fa/Sources/FastClusterWrapper/include/module.modulemap"
  -Xcc -fmodule-map-file="$fa/Sources/MachTaskSelfWrapper/include/module.modulemap")

# FluidAudio: its Swift sources (no TTS: the app speaks nothing) as one static module, and its two C helpers.
# It is the slow part of the build (minutes), so it is kept in the cache, shared by worktrees, keyed by what goes in.
fa_key=$(printf '%s\n' "$fa_rev" "$patches" "$("$swiftc" --version 2>&1)" "$(basename "$sdk")" "${swift_flags[*]}" |
  sha256sum | cut -c1-16)
fa_out=$cache/fluidaudio-$fa_key
if [ ! -f "$fa_out/FluidAudio.o" ]; then
  tmp=$fa_out.tmp.$$
  rm -rf "$tmp" && mkdir -p "$tmp"
  # Package.swift's TTS trait is left off, so every TTS/ file compiles to nothing (each is `#if TTS`).
  mapfile -t fa_srcs < <(find "$fa/Sources/FluidAudio" -name '*.swift' | sort)
  "$swiftc" "${swift_flags[@]}" -swift-version 6 -D Diarizer "${fa_cmods[@]}" \
    -module-name FluidAudio -package-name FluidAudio -emit-module -emit-module-path "$tmp/FluidAudio.swiftmodule" \
    -c "${fa_srcs[@]}" -o "$tmp/FluidAudio.o"
  clang++ "${c_flags[@]}" -std=c++17 -I "$fa/Sources/FastClusterWrapper/include" \
    -c "$fa/Sources/FastClusterWrapper/FastClusterWrapper.cpp" -o "$tmp/FastClusterWrapper.o"
  clang "${c_flags[@]}" -I "$fa/Sources/MachTaskSelfWrapper/include" \
    -c "$fa/Sources/MachTaskSelfWrapper/MachTaskSelf.c" -o "$tmp/MachTaskSelf.o"
  # Another worktree may have finished the same build meanwhile: keep the first.
  mv -T "$tmp" "$fa_out" 2>/dev/null || rm -rf "$tmp"
fi

# Code both targets compile in: Sources/Shared, and Sources/Core once it exists (the Linux-tested core).
shopt -s nullglob
shared=(Sources/Shared/*.swift Sources/Core/*.swift)
shopt -u nullglob

# #available needs __isPlatformVersionAtLeast, which Linux clang has no iOS compiler-rt for (iFizBox's availability.c).
clang "${c_flags[@]}" -c Sources/Shared/availability.c -o "$out/availability.o"
link=(clang -target "$target" -isysroot "$sdk" -fuse-ld=lld --ld-path="$lld" -L "$sdk/usr/lib/swift"
  -Wl,-rpath,/usr/lib/swift -Wl,-dead_strip -Wl,-adhoc_codesign)

# The app: links FluidAudio (static) and llama.framework (embedded in Frameworks/). FoundationModels, only to ask whether
# Apple Intelligence is on (AppleModel.swift), weakly as in the keyboard below.
mapfile -t app_srcs < <(find Sources/App -name '*.swift' | sort)
# Hex's colours and motion, our glyph, and which of Apple's speech files the keyboard uses: the keyboard has them too.
app_srcs+=(Sources/Keyboard/{AppGlyph,HexTheme,KeyboardAppleSpeech}.swift)
"$swiftc" "${swift_flags[@]}" -swift-version 5 "${fa_cmods[@]}" -I "$fa_out" -F "$llama" \
  -module-name "$name" -c "${app_srcs[@]}" Sources/LiveActivity/*.swift "${shared[@]}" -o "$out/$name.o"
"${link[@]}" "$out/$name.o" "$out/availability.o" "$fa_out/FluidAudio.o" "$fa_out/FastClusterWrapper.o" \
  "$fa_out/MachTaskSelf.o" -F "$llama" -framework llama -lc++ -Wl,-rpath,@executable_path/Frameworks \
  -weak_framework FoundationModels -o "$out/$name"

# The keyboard extension: it records and runs Ribbon 1 itself, so it links FluidAudio and takes the files about Ribbon 1
# from the app. Text Edit 0.8B runs in it too, in a llama.cpp without Metal (llama.sh), whose headers are the app's: so
# the import must not link the app's framework by itself.
# FoundationModels (KeyboardCleanup.swift) is there from iOS 26 on: linked weakly, so that the keyboard still opens before.
# An appex starts in Foundation's NSExtensionMain, not in main. HostArbiter.c has to run while the keyboard is loaded.
clang "${c_flags[@]}" -c Sources/Keyboard/HostArbiter.c -o "$out/HostArbiter.o"
kb_from_app=(Sources/App/MemoryProbe.swift Sources/App/Session/{Guesser,LlamaEngine,RibbonFiles,RibbonFirstLoad,RibbonLoader}.swift)
"$swiftc" "${swift_flags[@]}" -swift-version 5 -application-extension "${fa_cmods[@]}" -I "$fa_out" -F "$llama" \
  -Xfrontend -disable-autolink-framework -Xfrontend llama -module-name "$kb_name" -c Sources/Keyboard/*.swift "${kb_from_app[@]}" "${shared[@]}" -o "$out/$kb_name.o"
"${link[@]}" -fapplication-extension -e _NSExtensionMain "$out/$kb_name.o" "$out/HostArbiter.o" "$out/availability.o" \
  "$fa_out/FluidAudio.o" "$fa_out/FastClusterWrapper.o" "$fa_out/MachTaskSelf.o" -F "$llama" -framework llama_keyboard \
  -Wl,-rpath,@executable_path/../../Frameworks -lc++ -lobjc \
  -weak_framework FoundationModels -o "$out/$kb_name"

# The full keyboard: a framework that the keyboard opens by name, and only when the setting is on (FullKeyboard.swift).
fk_name=FullKeyboard
fk_from_kb=(Sources/Keyboard/{FullKeyboardDoor,SpaceTrackpadFeedback,TrackpadCursor,TrackpadHaptics}.swift)
"$swiftc" "${swift_flags[@]}" -swift-version 6 -application-extension -module-name "$fk_name" \
  -c "${hex_files[@]/#/$hex/}" Sources/FullKeyboard/*.swift "${fk_from_kb[@]}" -o "$out/$fk_name.o"
"${link[@]}" -dynamiclib -fapplication-extension -install_name "@rpath/$fk_name.framework/$fk_name" \
  "$out/$fk_name.o" "$out/availability.o" -lobjc -o "$out/$fk_name"

# The Live Activity of a meeting: a WidgetKit extension. NSExtensionMain finds its @main type; started in main itself,
# it crashes in ExtensionFoundation.
"$swiftc" "${swift_flags[@]}" -swift-version 5 -application-extension \
  -module-name "$la_name" -c Sources/LiveActivity/*.swift Sources/LiveActivity/Widget/*.swift -o "$out/$la_name.o"
"${link[@]}" -fapplication-extension -e _NSExtensionMain "$out/$la_name.o" "$out/availability.o" -o "$out/$la_name"
if [ "$mode" = --compile ]; then echo "$out/$name, $out/$kb_name, $out/$fk_name, $out/$la_name (compiled)"; exit 0; fi

ipa=$out/ipa
app=$ipa/Payload/$name.app
appex=$app/PlugIns/$kb_name.appex
activity=$app/PlugIns/$la_name.appex
rm -rf "$ipa"
mkdir -p "$app/Frameworks" "$appex" "$activity"
plist() { sed -e "s/@VERSION@/$version/" -e "s/@BUILD@/$build/" -e "s/@MIN@/$min/" "$1" > "$2"; }
ents() { sed -e "s/@APP_GROUP@/$app_group/" "$1" > "$2"; }
cp "$out/$kb_name" "$appex/$kb_name"
# The dots' shader, as source: there is no Metal compiler for Linux, so the phone compiles it (DotScope.swift).
cp Sources/Keyboard/DotScopeShader.metal "$appex/"
plist Bundle/Keyboard-Info.plist "$appex/Info.plist"
ents Bundle/Keyboard.entitlements "$out/$kb_name.entitlements"
cp "$out/$la_name" "$activity/$la_name"
plist Bundle/Activity-Info.plist "$activity/Info.plist"
python3 -I intent_metadata.py "$la_name" "$activity"
python3 -I intent_metadata.py "$name" "$app"
cp "$out/$name" "$app/$name"
# With the ggml_cpu_* frameworks, of which the app and the keyboard each open their one for the phone's chip.
cp -R "$llama"/*.framework "$app/Frameworks/"
rm -rf "$app/Frameworks/llama.framework/Headers" "$app/Frameworks/llama.framework/Modules"
fk=$app/Frameworks/$fk_name.framework
mkdir -p "$fk"
cp "$out/$fk_name" "$fk/$fk_name"
cp "${hex_words[@]/#/$hex/}" "$fk/"
plist Bundle/FullKeyboard-Info.plist "$fk/Info.plist"
plist Bundle/App-Info.plist "$app/Info.plist"
ents Bundle/App.entitlements "$out/$name.entitlements"
printf 'APPL????' > "$app/PkgInfo"
# The home screen icon (App-Info.plist, CFBundleIcons), rendered from icon/icon.svg.
cp icon/AppIcon60x60@2x.png icon/AppIcon60x60@3x.png "$app/"
# About shows these: the licenses ask that they come with the app.
cp ../NOTICE "$app/NOTICE.txt"
cp ../docs/licenses/Apache-2.0.txt "$app/Apache-2.0.txt"
if [ "$mode" = --device ]; then
  # zsign puts one set of entitlements on the app and the keyboard, so both get the profile's App Group.
  sign_dir=${OWL_SIGN_DIR:-$HOME/.local/share/ifizbox-rig/sign}
  zsign=${ZSIGN:-$HOME/.local/share/ifizbox-rig/zsign}
  for f in "$sign_dir/cert.pem" "$sign_dir/key.pem" "$sign_dir/app.mobileprovision" "$zsign"; do
    [ -f "$f" ] || { echo "ios build: --device needs $f" >&2; exit 1; }
  done
  # The device tests' speech: 16.9 s of English speech from FluidAudio's own tests (Apache-2.0, NOTICE).
  cp "$fa/Tests/FluidAudioTests/ASR/Parakeet/SlidingWindow/Fixtures/03-diff-explanation-16.9s.wav" "$app/ribbon-sample.wav"
  if [ -n "${OWL_TEST_WAV:-}" ]; then cp "$OWL_TEST_WAV" "$app/test-input.wav"; fi
  python3 -I device_sign.py "$sign_dir/app.mobileprovision" "$bundle_id" "$out/device.entitlements" \
    "$app/Info.plist" "$appex/Info.plist" "$activity/Info.plist"
  rm -f "$out/$name-device-in.ipa" "$out/$name-device.ipa"
  (cd "$ipa" && zip -qr -X "../$name-device-in.ipa" Payload)
  # zsign keeps a cache folder in the current directory, and signs the zipped IPA (comeover's Gotchas).
  (cd "$out" && "$zsign" -q -z 1 -k "$sign_dir/key.pem" -c "$sign_dir/cert.pem" -m "$sign_dir/app.mobileprovision" \
    -e device.entitlements -o "$name-device.ipa" "$name-device-in.ipa" >/dev/null)
  rm -f "$out/$name-device-in.ipa"
  [ -f "$out/$name-device.ipa" ] || { echo "ios build: zsign made no $out/$name-device.ipa" >&2; exit 1; }
  echo "$out/$name-device.ipa ($(du -h "$out/$name-device.ipa" | cut -f1))"
  exit 0
fi
# Ad hoc signatures that carry the entitlements, inside out: AltStore/SideStore read them to register the App Group
# for the user's Apple ID, then sign again with that ID.
sign() { "$rcodesign" sign "$@" >/dev/null 2>"$out/rcodesign.log" || { cat "$out/rcodesign.log" >&2; exit 1; }; }
for f in "$app"/Frameworks/*.framework; do sign "$f"; done
sign --entitlements-xml-file "$out/$kb_name.entitlements" "$appex"
sign "$activity"
sign --entitlements-xml-file "$out/$name.entitlements" "$app"

rm -f "$out/$name-unsigned.ipa"
(cd "$ipa" && zip -qr -X "../$name-unsigned.ipa" Payload)
echo "$out/$name-unsigned.ipa ($(du -h "$out/$name-unsigned.ipa" | cut -f1))"
