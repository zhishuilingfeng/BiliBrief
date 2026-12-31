# 从源码构建

仓库锁定依赖版本，手动构建使用 Flutter 3.50.4 和 Dart 3.14。首次构建需要互联网下载 Flutter 插件、模型推理库和原生工具链，应用模型单独安装。运行命令前切换到包含 `pubspec.yaml` 的项目根目录。

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
```

## 打包

| 平台 | 环境 | 命令 |
| --- | --- | --- |
| Windows x64 | Visual Studio 的使用 C++ 的桌面开发工作负载 | `flutter build windows --release --no-pub` |
| Android ARM64 | Android SDK、NDK、JDK 21 | `flutter build apk --release --no-pub --split-per-abi --target-platform android-arm64` |
| iOS | macOS、Xcode、iOS SDK | `flutter build ios --release --no-codesign --no-pub` |

[GitHub Actions 工作流](../.github/workflows/build.yml)通过 Run workflow 手动启动。可选择单端或全部。构建只读源码，执行脚本不会把本机模型、签名文件或个人资料提交到仓库。

Android 发行需要自己的签名。未配置时使用测试密钥，GitHub Actions 的临时密钥不能用于跨次升级。正式维护者可在本地用未跟踪的 `android/key.properties` 提供 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`，或者在受控的本地环境独立完成发行签名。请保管原始密钥，避免把密码和密钥文件发到代码托管平台。详见 [Android 签名指南](https://developer.android.com/studio/publish/app-signing) 和 [Flutter 的 Android 发行说明](https://docs.flutter.dev/deployment/android)。

iOS 的 `--no-codesign` 产出需要开发者自行签名。将 `build/ios/iphoneos/Runner.app` 放进 `Payload/` 并压缩即可保存未签名 IPA。真机安装参见 [使用指南](guide.md#iphone) 和 [Flutter 的 iOS 发行说明](https://docs.flutter.dev/deployment/ios)。

## Windows 命令行

Windows 可执行程序同时提供批处理模式。输入为普通视频链接、BV/av 编号或本地路径。输出必须是尚不存在的 Markdown 文件，父目录必须已存在。命令行不会自动下载模型，也不会写入界面中的笔记库。可先通过界面安装所需模型。

```powershell
# 在解压的文件夹中执行。Windows 图形程序用 Start-Process 等待任务结束。
$job = Start-Process -FilePath .\bilibrief.exe -ArgumentList '--summarize BV1zx411g7gq lecture.md --quality' -Wait -PassThru -WindowStyle Hidden
$job.ExitCode
```

`--light`、`--standard`、`--quality` 和 `--extract` 四选一。前三个指定本地 Qwen 模型，最后一个直接摘录原句。可附加 `--cpu` 禁用总结模型的 GPU 加速。未指定模型时，优先已安装的精细模型，否则选标准模型。返回码 0 为成功，1 为处理失败，64 为参数不正确，66 为输入文件不存在，73 为输出无法创建或已存在。

## 测试和维护

- `test/core_test.dart` 验证链接、分 P、字幕格式、时间、Markdown 往返、重采样和本地笔记库。
- `test/pipeline_test.dart` 使用内存中的模拟响应验证字幕优先级、回退、模型完整性和分段覆盖。
- `test/offline_test.dart` 验证无模型时的跨设备笔记往返、中文路径、批处理防覆盖及取消任务。
- `test/view_test.dart` 在宽度 320、390、768、1024 和 1440 下检查主界面、阅读、原文定位与模型设置。可传入 `BRIEF_FONT` 和 `BRIEF_SHOTS` 两个 dart-define 保存本地截图。这些是 Flutter 组件测试，不代表真机测试。
- `dart run tool/check_download.dart` 只下载小型词表，检查完整下载和断点续传。`dart run tool/check_video.dart <链接>` 查询公开元数据、字幕或可用音轨数量。这两个网络测试不随默认测试运行。
- `dart run tool/check_ai.dart <GGUF路径> [cpu]` 使用内置原创示例在本地推理。`tool/check_speech.dart` 可单独验证语音模型。独立 Dart 进程需能找到对应的原生运行库。
- `flutter test --no-pub tool/render_icons.dart` 使用仓库内的 Phosphor 子集重建应用图标。原图标字体保留 [MIT 许可](../assets/icons/LICENSE)。

## 代码入口

`lib/services/task.dart` 组织一次任务。`bilibili.dart` 负责 B 站数据读取，`transport.dart` 校验域名、重定向和下载大小。`decoder.dart` 调用平台原生解码器，`speech.dart` 把 PCM 分窗识别。`summarizer.dart` 按片段归纳后合并要点和结论，时间取自 `lib/core/outline.dart` 中的输入片段。`lib/core/markdown.dart` 实现 Markdown 往返。新增平台时应隔离平台链接、授权和媒体获取逻辑，复用转写和笔记流程。
