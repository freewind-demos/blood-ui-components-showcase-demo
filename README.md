## 简介

使用 Blood 0.0.27 的原生 GPU UI 框架 `pkg/ui`（含 `ui.kit` 全部内置组件、`ui.TextField` 单行输入、`SharedDocument` 多行编辑器、`canvas` GPU 动效与亮暗主题切换），构建一个可直接在 macOS Metal 上运行的组件展示桌面应用。

## 快速开始

### 环境要求

原生支持平台为 macOS 15+（Apple Silicon，Xcode Command Line Tools 16.3+）或 Linux x86-64/arm64（Clang 19+、Vulkan、`wgpu-native` v29）。

Intel/AMD macOS（`x86_64-apple-darwin`）无官方预编译 `blood` 工具链，但可通过启用 AVX2 的 Docker Linux 容器（如 Colima `vmType: qemu`、`cpuType: host`）导出 LLVM IR，再用本机 Clang 编译链接为原生 Mach-O 可执行文件。

### 运行

在官方支持平台（Apple Silicon Mac / Linux）上直接运行：

```bash
blood check
blood run
```

在 Intel/AMD macOS（`x86_64-apple-darwin`）上通过 Docker 交叉导出 IR 并本地链接：

```bash
# 1. 在支持 AVX2 的 Linux 容器内校验并导出 LLVM IR
docker --context colima-blood exec blood-dev sh -lc '
  export PATH="/root/.blood/bin:$PATH"
  cd /demos/blood-ui-components-showcase-demo
  blood check --all-errors
  blood build blood_ui_components_showcase.main --emit ir --target x86_64-apple-darwin -o /scratch/ui-demo-ir
'

# 2. 在本机 macOS 用 Xcode Clang 编译 IR 与原生 Objective-C 宿主代码
cd /path/to/ui-demo-ir
clang -c -std=c2x -O2 -I native/p0000 native/p0000/linux/wayland_stubs.c -o .obj/native-0001.o
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/shell_mac.m -o .obj/native-0002.o
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/metal_mac.m -o .obj/native-0003.o
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/a11y_mac.m -o .obj/native-0004.o
clang --target=x86_64-apple-macosx15.0 -o blood-ui-showcase .obj/*.o -lm \
  -framework AppKit -framework Metal -framework QuartzCore -framework CoreText \
  -framework CoreGraphics -framework ImageIO -framework UniformTypeIdentifiers \
  -framework Carbon -framework CoreVideo -framework IOSurface

# 3. 启动窗口
./blood-ui-showcase
```

## 注意事项

1. Colima 默认使用 `vmType: vz`，会屏蔽 `avx` / `avx2` / `fma`，导致 `blood 0.0.27 (linux-x86_64)` 报 `CPU ISA level is lower than required`；需要独立新建 `--vm-type qemu --cpu-type host` 的 profile 才能暴露 AVX2，不会影响原有的 `default` profile。
2. Apple Clang 16.0.0 尚未支持 C23 的 `-std=c23` 与 `#embed` 指令；本机链接前需将 `native/p0000/mac/shaders_msl.h` 和 `shaders_metallib.inc` 中的 `#embed` 展开为普通 C 字节数组，并用 `-std=c2x` 编译（升级到 Xcode CLT 16.3+ 后可直接使用 `-std=c23`）。
3. 在本机 AMD Radeon RX 570（`x86_64` Metal 2，非统一内存）上，Blood 预编译的 `shaders.metallib` 会让 `glyph_vs` 管线（文字、`system_symbol`、Emoji 图标）静默输出 0 像素，而 `quad_vs`/`stroke_vs` 正常；最小测试已验证改为在 `open_ui_pipelines` 中直接从 `ui_shaders_msl` 源码编译（跳过 `newLibraryWithData:`）即可完整恢复（900/900 像素正常）。
4. 多行编辑器 `View.editor_in_styled`（`SharedDocument`）已接入自定义事件循环（`step_host_with` + `poll_window` + `route_event_dispatch_with` + `handle_editor_event`），支持点击聚焦、ASCII/Unicode 输入、回车换行、`Backspace`/`Delete`、`Left`/`Right`/`Home`/`End`（含 `Shift` 扩选）、`Cmd+A` 全选、`Cmd+Z`/`Cmd+Shift+Z` 撤销重做以及 `EV_PREEDIT`/`EV_COMMIT` 中文 IME 输入。
5. Blood 目前处于早期 pre-alpha 阶段（v0.0.27），1.0 之前不保证 API 与语法向后兼容。

## 教程

1. 关键概念与背景：`pkg/ui` 是 Blood 官方自带的 GPU 原生保留式 UI 框架，macOS 上直接走 Metal 与 CoreText，编译产物为约 2.4 MB 的独立 Mach-O 可执行文件，无 Electron 或 WebView 依赖。`ui.kit` 子模块提供了按钮、徽章、头像、卡片、分隔线、开关、复选框、单选组、分段选择、下拉选择、滑块、单行输入框、进度条、仪表、加载圈、滚动数字、骨架屏、折叠面板、提示框、空状态、气泡提示、提示条、菜单、弹出面板、对话框和抽屉等全部常用组件。
2. Demo 原理：整个应用采用 ELM 式单向数据流，由 `State` 持有所有组件的受控状态，`draw(s, mut v)` 根据状态声明界面树，`on(mut s, move msg, move cmds)` 处理交互消息并更新状态，再由 `provide { ui.WindowHost }` 下的自定义循环（`step_host_with` + `present` + `poll_window` + `route_event_dispatch_with`）驱动原生 GPU 窗口，同时把聚焦在多行 `SharedDocument` 编辑器上的键盘、换行与 IME 事件转发给 `Scene.mark_document` / `Scene.edit_document`。
3. 关键代码解读：顶部使用 `ui.kit.tabs`（`Underline` 形态）切换三个区域，右侧用 `ui.kit.segments` 在 `Theme.Dark` 与 `Theme.Light` 间实时切换；「基础组件」展示 `button`、`icon_button`、`badge`、`kbd`、`avatar_initials`、`card_titled`、`divider_oriented` 以及带 `Drift.Slide` 与 `Drift.Spin` GPU 帧级动画的 `v.canvas`；「输入控件」同时包含可交互的 `ui.kit.field`（`ui.TextField` + 实时回显）、多行 `v.editor_in_styled`（`SharedDocument`），以及 `switch`、三态 `checkbox`、`radio_group`、`segments`、`select` 和 `slider`；「反馈与浮层」演示 `progress_bar`、`meter`、`spinner`、由 `motion.Odometer` 驱动的 `rolling_number`、`skeleton`、`callout`、`accordion_section`、`empty_state` 以及可点击打开关闭的 `tooltip`、`menu`、`toast`、`popover`、`dialog` 和 `drawer`。
