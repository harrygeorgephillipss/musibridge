#!/usr/bin/env bash
# Compile-checks the plugin's Kotlin without the Android SDK or Gradle:
# kotlinc (from Maven Central) against Robolectric's android-all jar, the
# Flutter embedding jar and, for the MusicKit variant, the classes inside
# Apple's AARs in android/musickit-sdk/.
#
# This is a type check, not a build: it doesn't run AGP, process resources
# (R is stubbed) or validate the manifest. A real `flutter build apk` is
# still required. android-all also contains hidden framework APIs, so check
# new framework calls against developer.android.com as well.
#
# Usage: tool/check_android_kotlin.sh [cache-dir]
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
android="$here/android"
cache="${1:-${TMPDIR:-/tmp}/mochy-kotlin-check}"
mkdir -p "$cache"

KOTLIN=2.4.20
ANDROID_ALL=16-robolectric-13921718-2
M=https://repo1.maven.org/maven2

fetch() { # url file
  [ -s "$cache/$2" ] || curl -sSfL -o "$cache/$2" "$1"
}
fetch "$M/org/jetbrains/kotlin/kotlin-compiler-embeddable/$KOTLIN/kotlin-compiler-embeddable-$KOTLIN.jar" kotlin-compiler.jar
fetch "$M/org/jetbrains/kotlin/kotlin-build-tools-api/$KOTLIN/kotlin-build-tools-api-$KOTLIN.jar" kotlin-build-tools-api.jar
fetch "$M/org/jetbrains/kotlin/kotlin-stdlib/$KOTLIN/kotlin-stdlib-$KOTLIN.jar" kotlin-stdlib.jar
fetch "$M/org/jetbrains/kotlin/kotlin-script-runtime/$KOTLIN/kotlin-script-runtime-$KOTLIN.jar" kotlin-script-runtime.jar
fetch "$M/org/jetbrains/kotlin/kotlin-reflect/1.6.10/kotlin-reflect-1.6.10.jar" kotlin-reflect.jar
fetch "$M/org/jetbrains/kotlin/kotlin-daemon-embeddable/$KOTLIN/kotlin-daemon-embeddable-$KOTLIN.jar" kotlin-daemon.jar
fetch "$M/org/jetbrains/kotlinx/kotlinx-coroutines-core-jvm/1.8.0/kotlinx-coroutines-core-jvm-1.8.0.jar" coroutines.jar
fetch "$M/org/jetbrains/intellij/deps/trove4j/1.0.20200330/trove4j-1.0.20200330.jar" trove4j.jar
fetch "$M/org/jetbrains/annotations/13.0/annotations-13.0.jar" annotations.jar
fetch "$M/org/robolectric/android-all/$ANDROID_ALL/android-all-$ANDROID_ALL.jar" android-all.jar

engine="$(cat "$(dirname "$(command -v flutter)")/internal/engine.version")"
fetch "https://storage.googleapis.com/download.flutter.io/io/flutter/flutter_embedding_debug/1.0.0-$engine/flutter_embedding_debug-1.0.0-$engine.jar" "flutter_embedding-$engine.jar"

compiler_cp="$cache/kotlin-compiler.jar:$cache/kotlin-build-tools-api.jar:$cache/kotlin-stdlib.jar:$cache/kotlin-script-runtime.jar:$cache/kotlin-reflect.jar:$cache/kotlin-daemon.jar:$cache/coroutines.jar:$cache/trove4j.jar:$cache/annotations.jar"
cp="$cache/android-all.jar:$cache/flutter_embedding-$engine.jar:$cache/kotlin-stdlib.jar"

# Stand-in for the R class AGP generates from src/main/res.
rdir="$cache/rstub/app/mochy/apple_music"
mkdir -p "$rdir"
{
  echo "package app.mochy.apple_music;"
  echo "public final class R {"
  echo "  public static final class drawable { public static final int mochy_am_notification = 1; }"
  echo "  public static final class string {"
  grep -o 'name="[a-z_]*"' "$android/src/main/res/values/mochy_apple_music_strings.xml" | sed 's/name="\(.*\)"/    public static final int \1 = 2;/'
  echo "  }"
  echo "}"
} > "$rdir/R.java"

kotlinc() {
  java -cp "$compiler_cp" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler -no-stdlib -no-reflect -jvm-target 17 -Werror "$@"
}

echo "== nomusickit variant"
kotlinc -cp "$cp" -d "$cache/out-nomusickit" "$android/src/main/kotlin" "$android/src/nomusickit/kotlin" "$rdir/R.java"

shopt -s nullglob
aars=("$android"/musickit-sdk/*.aar)
if [ ${#aars[@]} -eq 0 ]; then
  echo "== musickit variant skipped: no AARs in android/musickit-sdk/"
  exit 0
fi
sdk_cp=""
for aar in "${aars[@]}"; do
  dir="$cache/aar/$(basename "$aar" .aar)"
  mkdir -p "$dir"
  unzip -oq "$aar" classes.jar -d "$dir"
  sdk_cp="$sdk_cp:$dir/classes.jar"
done
echo "== musickit variant (${#aars[@]} AARs)"
kotlinc -cp "$cp$sdk_cp" -d "$cache/out-musickit" "$android/src/main/kotlin" "$android/src/musickit/kotlin" "$rdir/R.java"
echo "OK"
