# Helium 光息

让一张唱片从墙上的画框里转出来。

光息是一套音乐投影实验。Mac 读取系统音频的节奏和汽水音乐的曲目信息，极米投影仪在本机绘制光带、唱片和歌词。选中「越框」后，专辑封面先贴合真实画框，再向左侧墙面翻转，黑胶唱片从封套里滑出。

![绸光背景预览](stage/wall2.jpg)

上图为「绸光」背景。Mac 预览使用模拟节拍，投影端在播放时响应实际声音。当前的空间效果来自画框标定、透视变换和实时渲染。大模型生成场景与动态家具跟踪仍属探索方向。

## 运行环境

| 组件 | 版本与要求 |
| --- | --- |
| Mac 控制器 | Studio 5.1，Apple 芯片，macOS 14.2 或更新版本，Xcode 命令行工具 |
| 投影端 | 4.0，针对极米 H3S 开发，Android 8.0 起，OpenGL ES 3.0 |
| 连接 | 同一可信局域网，已授权的 Android SDK Platform-Tools 连接，设备端口 5555 |
| 音乐 | 节奏光效读取 Mac 系统混音。专辑封面、逐行歌词和越框模式依赖汽水音乐 Mac 客户端和可用的本地曲目信息 |
| 摄像头 | 安装标定或拍摄 Studio 时使用，日常播放无需开启 |

## 从源码构建

在仓库根目录运行以下命令。仓库已包含控制器的预览视频和缩略图。

```sh
bash make-mac.sh
open "stage/Helium 光息.app"
```

投影端使用 JDK 17、Android SDK Platform 28 和 Build Tools 34。以下路径按本机 SDK 的安装位置调整。

```sh
export JAVA_HOME="$(/usr/libexec/java_home -v 17)"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export HELIUM_ANDROID_JAR="$ANDROID_HOME/platforms/android-28/android.jar"
export HELIUM_BUILD_TOOLS="$ANDROID_HOME/build-tools/34.0.0"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
bash make-projection.sh
```

构建会在 `stage/` 生成 `Helium.apk` 和本机签名文件。请自行妥善保存签名材料，后续升级需要同一签名。Mac 应用使用本地临时签名。仓库不含开发者的设备授权、签名密钥或拍摄记录。

## 第一次投射

1. 在自己的投影仪上完成调试授权。用 `adb devices` 确认设备处于 `device` 状态，将该设备序列号设为环境变量 `HELIUM_DEVICE`。
2. 运行 `adb -s "$HELIUM_DEVICE" install stage/Helium.apk` 安装投影端。控制器会从默认 Android SDK 目录或 Homebrew 目录查找 adb。自定义安装位置可通过 `HELIUM_ADB` 指定绝对路径并从同一终端启动控制器可执行文件。
3. 在 Mac 上点「极米 · H3S」，填写投影仪的局域网 IP，播放音乐后点「投射」。先选「纯光影」确认节拍和光带随声音变化。
4. 选择「越框」前，请按[几何标定说明](docs/guide.md#几何标定与复核)校准墙上的画框，更新 `app/FrameModel.java` 中的 `WALL` 并重新构建投影端。仓库中的坐标是示例值，移动投影仪、画框或调整梯形校正后需要重新标定。

## 使用与隐私

- [拍摄、音乐同步与标定指南](docs/guide.md) 介绍背景切换、权限、对时、拍摄和故障排查。
- 播放时，控制器向投影端发送频段强度、曲目信息、可用歌词与封面。获取封面会请求音乐服务的图片资源。客户端升级可能影响队列和歌词的读取。
- Studio 可用 iPhone 连续互通相机拍摄，取景预览显示在 Mac 上。录制会包含 Mac 的系统混音及通知声，影片保存在本机 `~/Movies/Helium/`。
- `bash frame/check.sh` 可离线检查示例画框的几何关系。使用 `bash studio/check.sh` 检查合成音画同步需要 FFmpeg、ffprobe 和 Python 3。
