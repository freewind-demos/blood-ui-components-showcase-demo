## 简介

使用 Blood 0.0.27 的原生 GPU UI 框架 `pkg/ui`（含 `ui.kit` 全部内置组件、`ui.TextField` 单行输入、`SharedDocument` 多行编辑器、`canvas` GPU 动效与亮暗主题切换），构建一个跨平台原生组件展示桌面应用。

## 快速开始

### 环境要求

原生支持平台为 macOS 15+（Apple Silicon，Xcode Command Line Tools 16.3+）或 Linux x86-64/arm64（Clang 19+、Vulkan、`wgpu-native` v29，且 x86-64 CPU 需支持 `x86-64-v3` / AVX2）。

### 运行

```bash
blood check
blood run
```

在无官方预编译工具链的 `x86_64-apple-darwin` 环境下，也可先在官方支持平台（如 Linux x86-64）上导出 LLVM IR，再用目标机 Clang 编译链接：

```bash
blood check --all-errors
blood build blood_ui_components_showcase.main --emit ir --target x86_64-apple-darwin -o out-ir
```

导出后在目标 macOS 上执行 `out-ir/bootstrap.sh`（或手动编译 `native/p0000/` 下的宿主代码并链接 AppKit、Metal、QuartzCore、CoreText、CoreGraphics、ImageIO、UniformTypeIdentifiers、Carbon、CoreVideo、IOSurface 等框架）即可生成可执行文件。

## 注意事项

1. **已知限制（`pkg/ui` 0.0.27 多行 textarea 无内置光标/选区/IME 坐标）**：`pkg/ui/slab/field.blood` 中的 `refresh_field_chrome_with` 遇到 `.MultiLine` 会直接 `continue`，只给 `.SingleLine`（`ui.kit.field` / `ui.TextField`）绘制光标、选区高亮和 IME 候选框位置。因此本 demo 的多行编辑区目前点击后可以正常输入文字、但看不到光标；待后续官方升级 `pkg/ui` 后再复测。
2. `Scene.new` 默认窗口 Id 为 `1`，使用 `SharedDocument` 时必须调用 `doc.mount(..., 1u64)`；传 `0u64` 会导致 `declare_editor_in` 匹配窗口失败而静默不渲染。
3. macOS 宿主源码使用 C23 的 `-std=c23` 与 `#embed`（需 Xcode CLT 16.3+）；在较旧的 Apple Clang 上需将 `shaders_msl.h` 与 `shaders_metallib.inc` 中的 `#embed` 展开为普通字节数组并改用 `-std=c2x` 编译。
4. 在部分非统一内存的 `x86_64` Metal 2 GPU 上，预编译的 `shaders.metallib` 可能让 `glyph_vs` 管线（文字、`system_symbol`、Emoji 图标）静默输出 0 像素；遇到此现象可在 `open_ui_pipelines` 中跳过 `newLibraryWithData:`，直接从 `ui_shaders_msl` 源码编译恢复。
5. Blood 目前处于早期 pre-alpha 阶段（v0.0.27），1.0 之前不保证 API 与语法向后兼容。

## 教程

1. 关键概念与背景：`pkg/ui` 是 Blood 官方自带的 GPU 原生保留式 UI 框架，macOS 上直接走 Metal 与 CoreText，Linux 上走 Vulkan 与 `wgpu-native`，编译产物为独立原生可执行文件，无 Electron 或 WebView 依赖。`ui.kit` 子模块提供了按钮、徽章、头像、卡片、分隔线、开关、复选框、单选组、分段选择、下拉选择、滑块、单行输入框、进度条、仪表、加载圈、滚动数字、骨架屏、折叠面板、提示框、空状态、气泡提示、提示条、菜单、弹出面板、对话框和抽屉等常用组件。
2. Demo 原理：整个应用采用 ELM 式单向数据流，由 `State` 持有所有组件的受控状态，`draw(s, mut v)` 根据状态声明界面树，`on(mut s, move msg, move cmds)` 处理交互消息并更新状态，再由 `provide { ui.WindowHost }` 下的自定义循环（`step_host_with` + `present` + `poll_window` + `route_event_dispatch_with`）驱动原生 GPU 窗口，同时把聚焦在多行 `SharedDocument` 编辑器上的键盘、换行与 IME 事件转发给 `Scene.mark_document` / `Scene.edit_document`。
3. 关键代码解读：顶部使用 `ui.kit.tabs`（`Underline` 形态）切换三个区域，右侧用 `ui.kit.segments` 在 `Theme.Dark` 与 `Theme.Light` 间实时切换；「基础组件」展示 `button`、`icon_button`、`badge`、`kbd`、`avatar_initials`、`card_titled`、`divider_oriented` 以及带 `Drift.Slide` 与 `Drift.Spin` GPU 帧级动画的 `v.canvas`；「输入控件」同时包含可交互的 `ui.kit.field`（`ui.TextField` + 实时回显）、多行 `v.editor_in_styled`（`SharedDocument`），以及 `switch`、三态 `checkbox`、`radio_group`、`segments`、`select` 和 `slider`；「反馈与浮层」演示 `progress_bar`、`meter`、`spinner`、由 `motion.Odometer` 驱动的 `rolling_number`、`skeleton`、`callout`、`accordion_section`、`empty_state` 以及可点击打开关闭的 `tooltip`、`menu`、`toast`、`popover`、`dialog` 和 `drawer`。
