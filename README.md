# 拾帧 · BiliBrief

把一条 B 站视频整理成**一句话结论、核心要点和可点击的时间轴**。电脑和手机各自在本机运行模型，无需账号、API Key 或配对。可以复制笔记、导出 Markdown，也能在另一台设备上离线阅读。

[下载测试版](https://github.com/zhishuilingfeng/BiliBrief/releases) · [安装和常见问题](docs/guide.md) · [示例字幕](docs/sample.srt) · [从源码构建](docs/build.md)

<p>
  <img width="64%" alt="Windows 工作台，粘贴 B 站链接或选择本地文件" src="docs/workspace.png">
  <img width="29%" alt="手机宽度下的笔记阅读页，显示示例结论和要点" src="docs/reader.png">
</p>

## 第一次使用

1. 打开拾帧。点「试读示例笔记」可以先看效果，完全不需要下载模型。
2. 粘贴 B 站分享文案、视频链接、b23.tv 短链接、BV 号或 av 号，点「开始总结」。分 P 视频保留链接里的 `p` 参数。Android 也可以从系统分享菜单发送文字给拾帧。
3. 拾帧优先读公开字幕。没有可用字幕时，才会尝试下载公开音轨，在本机识别语音。第一次需要你确认模型下载。
4. 点击时间点回看对应分 P。选择「原文」核对细节。用「导出 Markdown」保存到文件，再在另一台设备上点「导入本地文件」。

| 平台 | 文件 | 使用方式 |
| --- | --- | --- |
| Windows x64 | `BiliBrief-Windows-x64.zip` | 解压整个文件夹，打开 `bilibrief.exe` |
| Android 8.0 及以上，ARM64 | `BiliBrief-Android-arm64.apk` | 安装发行页上的 APK，首次建议选择轻量模型 |
| iPhone，iOS 16.4 及以上 | `BiliBrief-iOS-unsigned.ipa` | 未签名构建，不能直接安装。请按 [iPhone 指南](docs/guide.md#iphone) 完成自己的签名 |

## 选择本机模型

发行包不含模型。可在「本机模型」里下载或逐个导入已下载的原始文件。下载中断后可继续，使用前会校验文件长度与 SHA-256。[下载源、文件名和校验值](lib/services/models.dart)均可查看。

| 模型 | 文件大小 | 适用情况 |
| --- | ---: | --- |
| Qwen2.5 0.5B | 491 MB | 手机默认，适合简短材料 |
| Qwen2.5 1.5B | 1.12 GB | Windows 初次安装默认，适合日常使用 |
| Qwen3 4B Instruct 2507 | 2.50 GB | 电脑处理长课。Windows 首次启动时若已装好该模型，会优先使用 |
| SenseVoice Small | 240 MB | 无字幕或导入本地音视频时转写语音 |
| 原句摘录 | 无需总结模型 | 按原文提取代表句。输入为音频时仍需语音模型 |

## 内容和隐私

- **网络范围**　读取链接要访问 B 站及其内容分发域名。下载模型会访问 ModelScope、Hugging Face 或 HF Mirror。文本总结和语音识别都在当前设备运行。装好模型后，本地文件可以断网处理。
- **支持范围**　首版处理普通 B 站视频和本地文件。支持 SRT、VTT、TXT、B 站 JSON 字幕、常见音视频及拾帧导出的 Markdown。音视频格式受系统解码能力限制。暂不支持直播、番剧、画面 OCR 和其他网站的链接。
- **内容权限**　仅处理你有权使用的内容。拾帧不读取浏览器 Cookie，不提供登录或付费内容解锁。若平台没有返回可用字幕或音轨，可自行导入已有文件。
- **核对原文**　时间取自字幕或转写片段，模型不会生成时间值。自动转写可能听错术语、数字和人名，摘要也可能遗漏条件。重要信息请点击时间点核对。

## 项目

Flutter 3.50.4。三端共用 Dart 处理流程，分别通过 Media Foundation、MediaCodec 和 AVFoundation 解码音频。使用 [llamadart](https://pub.dev/packages/llamadart) 和 [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 本地推理。界面图标来自 [Phosphor Icons](assets/icons/LICENSE)。详见 [开发说明](docs/build.md)。
