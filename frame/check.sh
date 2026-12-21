#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
jdk="${JAVA_HOME:-tools/jdk/Contents/Home}/bin"
mkdir -p stage/geometry
"$jdk/javac" -d stage/geometry app/FrameModel.java frame/Check.java
"$jdk/java" -cp stage/geometry local.cppeng.helium.Check
