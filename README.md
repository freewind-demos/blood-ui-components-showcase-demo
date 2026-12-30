## 简介

使用 Blood 0.0.27 的原生 GPU UI 框架 `pkg/ui`（含 `ui.kit` 全部内置组件、`ui.TextField` 单行输入、`SharedDocument` 多行编辑器基础展示、`canvas` GPU 动效与亮暗主题切换），构建一个跨平台原生组件展示桌面应用。

## 快速开始

### 环境要求

原生支持平台为 macOS 15+（Apple Silicon，Xcode Command Line Tools 16.3+）或 Linux x86-64/arm64（Clang 19+、Vulkan、`wgpu-native` v29，且 x86-64 CPU 需支持 `x86-64-v3` / AVX2）。

### 运行

```bash
blood check
blood run
```

在 Apple Clang 16.0.0 或 AMD Metal 2 GPU（如 RX 570）的 `x86_64-apple-darwin` 本机环境下，直接运行内置脚本一键检查、导出 IR、兼容处理并链接启动：

```bash
chmod +x build.sh
./build.sh --run
```

该脚本会自动完成 `#embed` 展开、改用 `-std=c2x` 编译 macOS 宿主源码，并跳过预编译的 `shaders.metallib` 改由本机 Metal 驱动从源码编译 shader。

## 注意事项

1. `Scene.new` 默认窗口 Id 为 `1`，使用 `SharedDocument` 时必须调用 `doc.mount(..., 1u64)`；传 `0u64` 会导致窗口 Id 不匹配而不渲染。
2. 多行编辑器 `v.editor_in_styled` 在 `ui.run` 默认循环下仅作基础布局展示；单行输入 `ui.kit.field`（`ui.TextField`）已支持完整输入、编辑、撤销与中文 IME。
3. macOS 宿主源码使用 C23 的 `-std=c23` 与 `#embed`（需 Xcode CLT 16.3+）；在 Apple Clang 16.0.0 等较旧版本上需将 `shaders_msl.h` 与 `shaders_metallib.inc` 中的 `#embed` 展开为普通字节数组并改用 `-std=c2x` 编译。
4. 在部分非统一内存的 `x86_64` Metal 2 GPU（如 AMD Radeon RX 570）上，预编译的 `shaders.metallib` 可能让 `glyph_vs` 管线（文字、`system_symbol`、Emoji 图标）静默输出 0 像素；遇到此现象可在 `open_ui_pipelines` 中跳过 `newLibraryWithData:`，直接从 `ui_shaders_msl` 源码编译恢复。
5. Blood 目前处于早期 pre-alpha 阶段（v0.0.27），1.0 之前不保证 API 与语法向后兼容。

## 教程

1. 关键概念与背景：`pkg/ui` 是 Blood 官方自带的 GPU 原生保留式 UI 框架，macOS 上直接走 Metal 与 CoreText，Linux 上走 Vulkan 与 `wgpu-native`，编译产物为独立原生可执行文件，无 Electron 或 WebView 依赖。`ui.kit` 子模块提供了按钮、徽章、头像、卡片、分隔线、开关、复选框、单选组、分段选择、下拉选择、滑块、单行输入框、进度条、仪表、加载圈、滚动数字、骨架屏、折叠面板、提示框、空状态、气泡提示、提示条、菜单、弹出面板、对话框和抽屉等常用组件。
2. Demo 原理：整个应用采用 ELM 式单向数据流，由 `State` 持有所有组件的受控状态，`draw(s, mut v)` 根据状态声明界面树，`on(mut s, move msg, move cmds)` 处理交互消息并更新状态，再由 `provide { ui.WindowHost } { ui.run(...) }` 驱动原生 GPU 窗口、关闭/退出事件与事件循环。
3. 关键代码解读：顶部使用 `ui.kit.tabs`（`Underline` 形态）切换三个区域，顶栏预留 macOS 红绿灯安全上边距，右侧用 `ui.kit.segments` 在 `Theme.Dark` 与 `Theme.Light` 间实时切换；「基础组件」展示 `button`、`icon_button`、`badge`、`kbd`、`avatar_initials`、`card_titled`、`divider_oriented` 以及带 `Drift.Slide` 与 `Drift.Spin` GPU 帧级动画的 `v.canvas`；「输入控件」包含可交互的 `ui.kit.field`（`ui.TextField` + 实时回显）、基础展示用的多行 `v.editor_in_styled`（`SharedDocument`），以及 `switch`、三态 `checkbox`、`radio_group`、`segments`、`select` 和 `slider`；「反馈与浮层」演示 `progress_bar`、`meter`、`spinner`、由 `motion.Odometer` 驱动的 `rolling_number`、`skeleton`、`callout`、`accordion_section`、`empty_state` 以及可点击打开关闭的 `tooltip`、`menu`、`toast`、`popover`、`dialog` 和 `drawer`。
