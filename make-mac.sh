#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="stage/Helium 光息.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -swift-version 5 -O -target arm64-apple-macosx14.2 "$PWD"/controller/*.swift -o "$app/Contents/MacOS/Helium"
for i in 0 1 2 3 4; do cp "stage/wall$i.jpg" "$app/Contents/Resources/Look$i.jpg"; done
cp stage/Loop[1-4].mp4 "$app/Contents/Resources/"
if test -f stage/Helium.icns; then cp stage/Helium.icns "$app/Contents/Resources/"; fi
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.cppeng.Helium.Light</string>
<key>CFBundleName</key><string>Helium 光息</string>
<key>CFBundleDisplayName</key><string>Helium 光息</string>
<key>CFBundleExecutable</key><string>Helium</string>
<key>CFBundleIconFile</key><string>Helium</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>5.1</string>
<key>LSMinimumSystemVersion</key><string>14.2</string>
<key>NSCameraUseContinuityCameraDeviceType</key><true/>
<key>NSCameraUsageDescription</key><string>在 Studio 中使用所选 iPhone 或相机取景。点击开始录制后，影片仅保存在本机。</string>
<key>NSAudioCaptureUsageDescription</key><string>让投影跟随 Mac 音乐。仅当你在 Studio 点开始录制时，系统声音才会随影片保存在本机，不使用麦克风。</string>
<key>NSLocalNetworkUsageDescription</key><string>向本机已授权的极米传送音乐强度、当前专辑封面和歌词。</string>
<key>NSScreenCaptureUsageDescription</key><string>只读取汽水音乐窗口下方播放进度，供逐行歌词对时。不保存截图。</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
