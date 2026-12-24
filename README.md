# Felt

Felt 是一款 macOS 语音输入工具。在备忘录、邮件或编辑器里轻按一次 **右 Option（⌥）**，说完再按一次，文字就会写入光标所在的位置。还没想好写在哪儿？先说，结束时再复制全文。

支持 Apple Silicon · macOS 14 及以上 · [官网与在线演示](https://felt-mac.vercel.app/) · [下载最新 DMG](https://github.com/whhjdi/felt/releases/latest)

GitHub 发布版使用临时签名，未经 Apple 公证，macOS 可能会阻止打开。该版本可使用本地模型和语音大模型，无法加载要求同证书签名的插件。

![Felt 深色首页，展示听写快捷键、今日统计和最近记录](Docs/Images/home.png)

## 第一次听写

1. 双击打开 `Felt-版本号-arm64.dmg`，将左侧的 Felt 拖到右侧的「应用程序」文件夹。复制完成后推出磁盘映像，从「应用程序」打开 Felt。从源码构建请看[开发与构建](#开发与构建)。
2. 首次打开会自动显示引导。点「体验离线演示」即可在试说区练习快捷键，无需麦克风或模型。点「下一步」即可授权麦克风、选择识别渠道并启用听写，完成后点「进入首页」。以后可从「设置 → 通用 → 初次使用引导」重新查看。
3. 在引导里选择[识别渠道](#选择识别渠道)，添加本地模型目录、配置语音大模型或安装识别插件。跳过引导后也可以在「设置 → 听写」中配置。
4. 要在其他应用里输入，请在「系统设置 → 隐私与安全性 → 辅助功能」中允许 Felt。把光标放到输入框里，轻按 **右 Option（⌥）** 开始。

Felt 在前台时，快捷键在试说区内控制试说，在其他页面打开听写浮窗。说完后可点击「复制」或按回车复制结果，当前页面和输入框内容保持不变。

关闭主窗口后，Felt 会留在菜单栏。要更换快捷键或浮窗样式，打开「设置 → 快捷键与浮窗」。

| 默认快捷键 | 操作 |
| --- | --- |
| 轻按右侧 `⌥ Option` | 开始听写，再按一次结束 |
| 按住右侧 `⌥ Option` | 浮窗出现后说话，松开结束 |
| 右侧 `⌥ Option` + `V` | 在其他应用中粘贴上一句，成功听写后 5 分钟内有效 |
| `Esc` | 取消当前听写或关闭结果浮窗 |

## 试说区与个人词典

| 试说区 | 个人词典 |
| --- | --- |
| [![试说区，展示听写结果和三种浮窗样式](Docs/Images/trial.png)](Docs/Images/trial.png) | [![个人词典，展示词条和替换预览](Docs/Images/dictionary.png)](Docs/Images/dictionary.png) |
| 预览浮窗，试试哪种方式更顺手。 | 把常听错的「派森」替换为 Python，保存前可先用例句验证。 |

**声波**只显示音量和时间。**随行**把浮窗放在光标附近，识别渠道支持实时转写时会显示草稿。**审阅**会等你确认后再写入，适合包含姓名、数字或代码的内容。

如果开始时没有输入框，可以边说边切换应用，停止录音时再确定写入位置。开始时已有输入框，Felt 会记住原位置。没有可写位置或原位置发生变化时，浮窗会保留全文供你手动复制。若已尝试写入但无法确认结果，请先检查原位置，避免重复粘贴。

## 选择识别渠道

| 使用方式 | 如何配置 | 音频去向 |
| --- | --- | --- |
| 本地识别 | 在「设置 → 模型服务」添加本地模型目录，选择语言并检查加载 | 在 Mac 上处理，停止后输出全文 |
| 语音大模型 | 填写服务地址、模型 ID 和所需的 API Key | 停止后将完整录音和提示词一次发送给所选服务 |
| 可选识别插件 | 在「设置 → 听写 → 语音输入」点击「添加识别引擎」，选择解压后的 `FeltSpeech.bundle` | 插件在本机运行，使用云端渠道时会联网发送音频 |

**想全程离线使用，选择「本地识别」和「原始听写」。** 本地识别失败时，Felt 不会自动改用云端。

<details>
<summary>本地模型目录与文件要求</summary>

Felt 自动查找 `~/Library/Application Support/Felt/Models/` 下的一级子目录。也可以点击「添加目录」选择其他位置，模型文件会留在原处。请使用适用于 sherpa-onnx 的模型包，并保留配套权重文件。

| 模型 | 必需文件 |
| --- | --- |
| SenseVoice | `model.int8.onnx` 或 `model.onnx`，以及 `tokens.txt` |
| Whisper | 同前缀的 `*-encoder.onnx`、`*-decoder.onnx` 和 `*-tokens.txt` |
| Qwen3-ASR | `conv_frontend.onnx`、`encoder.onnx`、`decoder.onnx` 和 `tokenizer/` |

更换文件后点「刷新」，再点「检查加载」。Whisper 不支持直接加载 PyTorch 或 GGML 权重。

</details>

<details>
<summary>语音大模型与文字润色</summary>

语音大模型需要兼容 OpenAI Chat Completions、支持 WAV 格式的 `input_audio` 并返回文字。它会一次完成转写和整理，再应用个人词典。不会额外调用文字润色服务。测试连接会发送 0.4 秒合成静音和提示词，可能产生费用。

本地识别和插件渠道默认使用「原始听写」，只应用个人词典。需要精简、翻译或自定义整理时，在「设置 → 模型服务 → 文字润色」配置兼容 OpenAI 的接口，再到「听写 → 文字输出」选择处理方式。

润色服务接收词典替换后的文字和提示词，不会收到录音、完整词典或输入框上下文。请求失败或超时会使用词典处理后的原文。两类服务的 API Key 独立保存在 macOS 登录钥匙串中。

</details>

<details>
<summary>安装、更新与卸载插件</summary>

插件单独分发。安装后，在「识别渠道」中选择新增的渠道。需要更新或卸载时，回到「设置 → 听写 → 语音输入」操作。卸载保留个人词典、听写记录和设备配置。

Felt 会在安装和启动插件时检查标识、签名和接口版本。插件与主程序须使用同一证书签名，临时签名的开发版无法加载该插件。插件安装在 `~/Library/Application Support/Felt/Plugins/`。

</details>

## 隐私与记录

- **录音与文字**　Felt 不保存录音，听写记录默认关闭。「不留记录」只控制本机留存，使用云端识别或文字润色时仍会发送相应内容。
- **本机数据**　个人词典、手动保存的草稿和已开启的听写记录以明文保存在 `~/Library/Application Support/Felt/library.json`。关闭记录不会删除已有内容，可在「设置 → 隐私与记录」中清除。
- **跨应用写入**　Felt 不在已识别的密码框中启动听写。部分应用需要临时使用系统剪贴板完成粘贴。若剪贴板未被其他操作更新，Felt 会尝试恢复原内容。剪贴板管理器可能保留定稿。
- **终端**　对识别为 xterm 的内嵌终端，Felt 只尝试粘贴一次，不发送回车。含换行或控制字符的内容需手动复制。

## 开发与构建

准备 Apple Silicon Mac、Xcode、Swift 6、XcodeGen 和 uv。测试另需 Go 1.24 或以上。首次构建会下载并校验 sherpa-onnx-core 2.0.2，运行时无需 Python。主程序可独立构建。

```sh
xcodegen generate
xcodebuild -project Felt.xcodeproj -scheme Felt -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build build
CONFIGURATION=Release Scripts/test.sh
```

构建产物位于 `.build/Build/Products/Release/Felt.app`。测试使用合成音频和本机模拟服务，不需要真实录音。

### 本机签名与更新

在尚未安装 Felt 的新 Mac 上，首次运行 `Scripts/create-local-identity.sh` 创建本机签名身份。随后安装或更新都使用以下命令。

```sh
Scripts/install-local.sh
```

脚本会构建、签名、运行测试并验证签名一致性，再替换「应用程序」中的 Felt。加 `--build-only` 可仅构建和验证。请沿用原签名身份，保留 `~/Library/Application Support/Felt/Signing/` 中的指纹文件。本机自签名版本未经 Apple 公证。

### 制作 macOS 安装包

运行 `Scripts/install-local.sh --build-only` 后执行 `Scripts/dmg.sh` 制作带拖放指引的 DMG。也可用 `Scripts/package.sh` 制作 PKG。两种产物均保存在 `.build/packages/`。安装目标为 `/Applications/Felt.app`，可选插件单独分发。DMG 脚本使用 uv 运行 dmgbuild 并校验磁盘映像，PKG 脚本会解包核对应用内容和代码签名。

未设置 `INSTALLER_IDENTITY` 时只生成本地测试用的未签名安装包。可通过该变量指定安装器签名身份。脚本不执行 Apple 公证。

### 持续集成

提交到 `main` 或创建、更新 PR 时，[CI](https://github.com/whhjdi/felt/actions/workflows/ci.yml) 会并行运行两组检查，也可以手动触发。

- macOS 在 Apple Silicon 上构建 Release 版应用，运行会话测试和离线契约测试。
- 官网在 Linux 上用 `npm ci` 安装锁定的依赖，构建静态页面，检查下载链接和两套主题截图。

### GitHub Releases

1. 打开 [Release 工作流](https://github.com/whhjdi/felt/actions/workflows/release.yml)，点 **Run workflow**，选择 `main`。
2. 选择 `bump`。默认 `patch`，无需填写版本号。自动模式以 GitHub 最新正式 Release 为基准，每次运行都会重新计算。只有选择 `custom` 时才填写 `custom_version`，例如 `0.1.1` 或 `v0.1.1`。
3. 保持 `publish` 关闭即可试构建。从本次运行的 Artifacts 下载带版本号的压缩包，其中包含 DMG 和 `SHA256SUMS`。试构建不会创建标签、发布 Release 或占用版本号。
4. 正式发布时，确认 `main` 指向预期提交，勾选 `publish`。如需锁定已测试的版本号，选择 `custom`。工作流重新构建、测试并校验安装包后，在本次提交上创建对应标签并发布 GitHub Release。已有标签不会被移动。

例如，最新正式版为 `v0.1.0` 时，`patch` 生成 `v0.1.1`，`minor` 生成 `v0.2.0`，`major` 生成 `v1.0.0`。首次发布还没有正式版本时，请用 `custom`。手动构建不会修改源码中的默认版本。

仍支持推送 `v*` 标签自动发布。使用这条路径前，需要同步更新 `project.yml` 和 Xcode 工程的版本号，构建出的应用版本必须与标签一致。

[交互设计](Design/README.md) · [架构说明](Design/Architecture.md) · [听写会话状态机](Felt/Core/Session.swift)
