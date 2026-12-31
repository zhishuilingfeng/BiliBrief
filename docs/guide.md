# 安装和使用

[返回项目主页](../README.md) · [GitHub 发行页](https://github.com/zhishuilingfeng/BiliBrief/releases)

## Windows

1. 在发行页的 Assets 中下载 `BiliBrief-Windows-x64.zip`。用系统的「全部解压」把文件放到可写的目录。保留 `data` 目录、所有 DLL 和程序在一起。
2. 双击 `bilibrief.exe`。这是未做 Windows 代码签名的测试包。可以先用 `Get-FileHash .\BiliBrief-Windows-x64.zip` 核对发行页的 `SHA256SUMS.txt`。
3. 左下角「本机模型」里选择模型。内存和显存充足时，建议用 Qwen3 4B 总结长课。Windows 优先尝试 Vulkan，如果加载失败可在模型页开启「仅用 CPU 总结」。

**便携模式**　第一次启动前，在 EXE 同目录新建 `BiliBrief-data`，拾帧就会把设置、笔记和模型放在这里。没有该目录时使用系统的应用支持目录。更新便携版时请保留整个 `BiliBrief-data` 文件夹，避免覆盖或公开分享其中的个人笔记。

## Android

使用 64 位 ARM 设备和 Android 8.0 或更新系统。在项目发行页下载 APK，核对 SHA-256 后按系统提示安装。从 B 站复制链接，或使用系统的文字分享菜单选择「拾帧」。如果视频应用没有提供系统文字分享入口，请直接粘贴链接。

建议先用轻量模型测试短视频。转写期间保持应用在前台，长课处理会消耗存储、电量和内存。升级请使用同一来源、签名一致的 APK。若安装过自己编译的测试包，请先导出重要笔记再处理签名冲突。

## iPhone

支持 iOS 16.4 及以上。发行页上的 IPA 供签名和测试使用，没有附带 Apple 开发证书、描述文件或 TestFlight 邀请。**下载后不能直接点开安装。** 如果只想在手机看电脑上的笔记，可以先把导出的 Markdown 存入「文件」，用本地文本或 Markdown 阅读器打开。

### 用 Mac 和 Xcode 在自己的设备上测试

1. 在 Mac 上按 [Flutter 的 iOS 配置指南](https://docs.flutter.dev/platform-integration/ios/setup) 准备 Flutter、Xcode 和设备。下载项目源码，运行 `flutter pub get --enforce-lockfile`。
2. 用 Xcode 打开 `ios/Runner.xcworkspace`，选择 Runner 目标。在 Signing & Capabilities 中开启自动签名，选择自己的 Team，并把 Bundle Identifier 改成自己可注册的唯一标识。
3. 连接自己的 iPhone，按系统提示信任设备并开启开发者模式。确认 Xcode 能使用所选签名后，在项目目录用 `flutter run --release -d <设备ID>` 安装。可用 `flutter devices` 查询设备 ID。
4. 从 B 站复制链接到拾帧。首次选择轻量模型。安装并下载模型后，手机可以单独处理视频。Personal Team 的签名需要定期更新，参见 [Apple 开发者账号说明](https://developer.apple.com/help/account/basics/about-your-developer-account)。

### 只有 Windows 电脑时

如已有自己信任的 iOS 签名工具，可以用自己的 Apple 身份为发行页的未签名 IPA 签名。第三方工具例如 [AltStore Classic 的 Windows 安装指南](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) 提供另一条测试路径。拾帧没有在这类工具上完成实机验证。不要将 Apple 密码、证书、描述文件或签名私钥发到项目、聊天或陌生的在线签名站。

## 模型安装与跨设备使用

在「本机模型」中，点「下载」只安装文件，点「设为默认」才会切换总结模型。程序会在需要下载时确认文件大小。手机第一次下载轻量模型和语音模型合计约 731 MB，另需留出转写音频、文件导入和系统运行空间。

也可以在电脑上下载下列文件，通过数据线或自己的本地文件传输方式拷到另一设备，逐个点「导入模型」。语音转写需要两个文件。请保留原始内容，校验不通过的文件无法加载。

| 用途 | 文件 | 下载来源 |
| --- | --- | --- |
| 轻量总结 | `qwen2.5-0.5b-instruct-q4_k_m.gguf` | [Qwen](https://www.modelscope.cn/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF/files) |
| 标准总结 | `qwen2.5-1.5b-instruct-q4_k_m.gguf` | [Qwen](https://www.modelscope.cn/models/Qwen/Qwen2.5-1.5B-Instruct-GGUF/files) |
| 精细总结 | `Qwen3-4B-Instruct-2507-Q4_K_M.gguf` | [Unsloth 量化版](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/tree/main) |
| 语音转写 | `model.int8.onnx` 和 `tokens.txt` | [sherpa-onnx SenseVoice](https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/tree/main) |

## 试一条笔记

- **试读**　点首页的「试读示例笔记」。它是事先写好的界面示例，点击时间可查看对应原文。
- **自己生成**　保存项目中的 [示例字幕](sample.srt)，点「导入本地文件」。可先在「本机模型」选择「原句摘录」离线试用，再切换到已下载的模型重新总结。
- **真实链接**　粘贴普通视频分享文案、长短链接、BV 号、av 号或类似 `BV1zx411g7gq?p=2` 的分 P 标识。一次处理一个分 P。点时间回看 B 站，点该行右侧的原文图标可直接在本机核对这一段。链接中的定位参数由拾帧按时间轴重新生成。部分移动端播放器可能忽略时间参数。
- **已有字幕**　想关联 B 站原视频时，先粘贴链接，再导入 SRT、VTT 或 B 站 JSON 字幕，确认「关联视频」。需要联网查询视频信息。直接导入的本地文件会定位到转写原文。普通 TXT 没有时间标记，不生成时间轴。
- **带到另一台设备**　在笔记页选择「导出 Markdown」，传输生成的 `.md`，在另一台设备上选择「导入本地文件」。保留文件里的 `<!-- BiliBrief 1 -->` 标记和章节结构。导出只含笔记、时间轴和可用的原视频链接，不包含全文、模型、音视频或登录信息。离线可读笔记，打开 B 站仍需网络。

## 故障排查和隐私

- **没有取到字幕**　公开字幕和登录后能看到的字幕可能不同。拾帧会尝试公开音轨。有访问限制、仅有试看或请求受限时，请稍后再试，或导入自己有权使用的字幕、音频、视频文件。
- **无法读取本地文件**　文稿用 UTF-8，文件上限 8 MiB。字幕和转写每次至多 60 万字符、6 万段。音视频优先尝试有声音的 MP4、M4A、WAV 或 MP3。在线音轨下载上限为 512 MiB，语音转写最多 6 小时，建议按章节处理。
- **存储不足**　解码时会暂存 PCM。44.1 kHz 双声道 16 位音频每小时约占 635 MB。结束或取消后清理任务目录。异常中断时，超过 12 小时的旧音频任务会在下次启动时尝试清理。未完成的模型下载会保留供续传，可用「移除」清除。
- **模型内存不足**　先切到 0.5B，或用原句摘录。手机系统可能在内存紧张或切到后台时终止应用。长课可以在电脑端总结后导出阅读。
- **核对和删除**　本地笔记会保留原文供核对和重新生成。打开笔记后可删除。导出的文件、剪贴板和其他设备的副本需单独管理。应用没有云端同步，卸载或更换设备前请导出重要笔记。
