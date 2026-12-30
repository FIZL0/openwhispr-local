#!/usr/bin/env bash
# Build llama.cpp for iOS on Linux. Called by build.sh, which downloads and checks the source:
#   ios/llama.sh SOURCE OUT SDK LLD   -> OUT/llama.framework and OUT/ggml_cpu_{base,dotprod,i8mm}.framework, for the
#                                        app, and the same for the dictation keyboard: OUT/llama_keyboard.framework and
#                                        OUT/ggml_cpu_keyboard_{base,dotprod,i8mm}.framework
#
# Why not the release's xcframework: its CPU code is built for the oldest arm64 chip. iOS does not let an app use the
# GPU from the background, where a dictation is cleaned up, so cleanup runs on the CPU and needs the chip's own
# instructions. The CPU backend is therefore built three times, for the A12 (the oldest chip iOS 17 runs on), the A13
# (dot product) and the A15 (matrix multiply), each as a framework of its own. The app loads the best one the phone
# can run (LlamaBackend in LlamaCleaner.swift). llama.framework holds all the rest: ggml, Metal, BLAS (Accelerate) and llama.
#
# The dictation keyboard's has no Metal: ggml compiles Metal's kernels as soon as it starts, about 60 MB of the 176 MB
# a keyboard may use (docs/research/text-edit-in-keyboard.md).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src=$(realpath "$1") out=$2 sdk=$(realpath "$3") lld=$4
min=17.0 target=arm64-apple-ios17.0
jobs=${OWL_JOBS:-$(( $(nproc) > 8 ? 8 : $(nproc) ))}

rm -rf "$out"
mkdir -p "$out/obj" "$out/gen"
out=$(realpath "$out")
ggml=$src/ggml/src

part() { sed -n "s/^set(GGML_VERSION_$1 \\([0-9]*\\))/\\1/p" "$src/ggml/CMakeLists.txt"; }
ggml_version=$(part MAJOR).$(part MINOR).$(part PATCH)
sed -e "s/@GGML_VERSION@/$ggml_version/" -e "s/@GGML_BUILD_COMMIT@/source/" -e "s/@GGML_VERSION_MAJOR@/$(part MAJOR)/" \
  -e "s/@GGML_VERSION_MINOR@/$(part MINOR)/" -e "s/@GGML_VERSION_PATCH@/$(part PATCH)/" \
  "$ggml/ggml-version.h.in" > "$out/gen/ggml-version.h"
sed -e "s/@LLAMA_VERSION@/$(basename "$src")/" -e "s/@LLAMA_BUILD_COMMIT@/source/" \
  "$src/src/llama-version.h.in" > "$out/gen/llama-version.h"

common=(-target "$target" -isysroot "$sdk" -O3 -DNDEBUG -fPIC -w
  -D_DARWIN_C_SOURCE -D_XOPEN_SOURCE=600 -DGGML_SCHED_MAX_COPIES=4 -DACCELERATE_NEW_LAPACK -DACCELERATE_LAPACK_ILP64
  -I "$out/gen" -I "$src/include" -I "$src/ggml/include" -I "$ggml")

# compile NAME FLAGS... -- FILES...: each file to obj/NAME/, several at a time.
compile() {
  local dir=$out/obj/$1
  shift
  mkdir -p "$dir"
  printf '"%s"\n' "${common[@]}" > "$dir/flags"
  while [ "$1" != -- ]; do printf '"%s"\n' "$1" >> "$dir/flags"; shift; done
  shift
  # The path is in the object's name: two folders have a quants.c.
  printf '%s\0' "$@" | xargs -0 -P "$jobs" -I{} bash -euc '
    std=; cc=clang
    case $1 in *.cpp) cc=clang++ std=-std=c++17 ;; *.c) std=-std=c11 ;; esac
    exec $cc @"$2/flags" $std -c "$1" -o "$2/${1//\//_}.o"' _ {} "$dir"
}

# Metal's kernels go in as source and are compiled on the phone (ggml-metal/CMakeLists.txt, GGML_METAL_EMBED_LIBRARY).
metal_asm=()
for kernel in "$ggml"/ggml-metal/kernels/*.metal; do
  kind=$(basename "$kernel" .metal)
  case $kind in fa_common|fa_vec_common) continue ;; esac
  heads=("$ggml/ggml-metal/kernels/common.h")
  for h in dequantize.h quantize.h fa_common.metal fa_vec_common.metal; do
    if grep -q "#include \"$h\"" "$kernel"; then heads+=("$ggml/ggml-metal/kernels/$h"); fi
  done
  one=$out/gen/metal-$kind.metal
  cat "${heads[@]}" "$kernel" |
    sed -e '/#include "common.h"/d' -e '/#include "dequantize.h"/d' -e '/#include "quantize.h"/d' \
      -e '/#include "fa_common.metal"/d' -e '/#include "fa_vec_common.metal"/d' -e '/#pragma once/d' |
    sed -e "/__embed_ggml-common.h__/r $ggml/ggml-common.h" -e '/__embed_ggml-common.h__/d' |
    sed -e "/#include \"ggml-metal-impl.h\"/r $ggml/ggml-metal/ggml-metal-impl.h" -e '/#include "ggml-metal-impl.h"/d' > "$one"
  sym=${kind//-/_}
  printf '.section __DATA,__ggml_metallib\n.globl _ggml_metallib_%s_start\n_ggml_metallib_%s_start:\n.incbin "%s"\n.globl _ggml_metallib_%s_end\n_ggml_metallib_%s_end:\n' \
    "$sym" "$sym" "$one" "$sym" "$sym" > "$out/gen/metal-$kind.s"
  metal_asm+=("$out/gen/metal-$kind.s")
done

a12=-mcpu=apple-a12
# #available needs __isPlatformVersionAtLeast, as in build.sh.
compile availability $a12 -- "$here/Sources/Shared/availability.c"
compile base $a12 -- "$ggml"/{ggml.c,ggml.cpp,ggml-alloc.c,ggml-backend.cpp,ggml-backend-meta.cpp,ggml-opt.cpp} \
  "$ggml"/{ggml-threading.cpp,ggml-quants.c,gguf.cpp}
compile reg $a12 -DGGML_USE_METAL -DGGML_USE_BLAS -- "$ggml"/{ggml-backend-dl.cpp,ggml-backend-reg.cpp}
compile reg-keyboard $a12 -DGGML_USE_BLAS -- "$ggml"/{ggml-backend-dl.cpp,ggml-backend-reg.cpp}
compile metal $a12 -DGGML_METAL_EMBED_LIBRARY -DGGML_METAL_NDEBUG -- "$ggml"/ggml-metal/*.{cpp,m} "${metal_asm[@]}"
compile blas $a12 -DGGML_BLAS_USE_ACCELERATE -- "$ggml/ggml-blas/ggml-blas.cpp"
# The models in batches of 16, as upstream's CMake does (UNITY_BUILD): some files lean on what the one before included.
n=0
for f in "$src"/src/models/*.cpp; do printf '#include "%s"\n' "$f" >> "$out/gen/models-$((n++ / 16)).cpp"; done
compile llama $a12 -I "$src/src" -I "$src/src/models" -- "$src"/src/*.cpp "$out"/gen/models-*.cpp

# framework NAME LINK_FLAGS...: a dynamic library as NAME.framework, the form every signer knows.
framework() {
  local name=$1 dir=$out/$1.framework
  shift
  mkdir -p "$dir"
  clang++ -target "$target" -isysroot "$sdk" -fuse-ld=lld --ld-path="$lld" -dynamiclib -Wl,-dead_strip \
    -Wl,-adhoc_codesign -install_name "@rpath/$name.framework/$name" "$@" "$out"/obj/availability/*.o \
    -o "$dir/$name"
  cat > "$dir/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>$name</string>
	<key>CFBundleIdentifier</key><string>org.ggml.${name//_/-}</string>
	<key>CFBundleName</key><string>$name</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
	<key>MinimumOSVersion</key><string>$min</string>
</dict>
</plist>
EOF
}
framework llama "$out"/obj/{base,reg,metal,blas,llama}/*.o -framework Foundation -framework Metal -framework Accelerate
framework llama_keyboard "$out"/obj/{base,reg-keyboard,blas,llama}/*.o -fapplication-extension -framework Foundation \
  -framework Accelerate
# The keyboard compiles with these headers too: they are the same.
mkdir -p "$out/llama.framework/Headers" "$out/llama.framework/Modules"
cp "$src/include/llama.h" "$src"/ggml/include/{ggml,ggml-alloc,ggml-backend,ggml-cpu,ggml-opt,gguf}.h "$out/llama.framework/Headers/"
printf 'framework module llama {\n  header "llama.h"\n  header "ggml-backend.h"\n  link "c++"\n  export *\n}\n' > "$out/llama.framework/Modules/module.modulemap"

# cpu NAME CHIP DEFINES...: the CPU backend for one generation of chips. cpu-feats.cpp asks the phone whether it can
# run it, so that file alone is compiled for the oldest chip.
cpu() {
  local name=$1 chip=$2 c=$ggml/ggml-cpu
  shift 2
  compile "$name" -mcpu="$chip" -I "$c" -DGGML_BACKEND_DL -DGGML_BACKEND_BUILD -DGGML_BACKEND_SHARED -DGGML_USE_ACCELERATE \
    -DGGML_USE_LLAMAFILE -DGGML_USE_CPU_REPACK -- "$c"/*.{c,cpp} "$c"/amx/*.cpp "$c"/tiled/*.cpp "$c"/llamafile/sgemm.cpp \
    "$c"/arch/arm/{quants.c,repack.cpp}
  compile "$name-feats" $a12 -DGGML_BACKEND_DL -DGGML_BACKEND_BUILD -DGGML_BACKEND_SHARED "$@" -- "$c/arch/arm/cpu-feats.cpp"
  framework "ggml_cpu_$name" "$out/obj/$name"/*.o "$out/obj/$name-feats"/*.o -F "$out" -framework llama -framework Accelerate
  framework "ggml_cpu_keyboard_$name" "$out/obj/$name"/*.o "$out/obj/$name-feats"/*.o -F "$out" -fapplication-extension \
    -framework llama_keyboard -framework Accelerate
}
cpu base apple-a12
cpu dotprod apple-a13 -DGGML_USE_DOTPROD
cpu i8mm apple-a15 -DGGML_USE_DOTPROD -DGGML_USE_MATMUL_INT8
rm -rf "$out/obj" "$out/gen"
