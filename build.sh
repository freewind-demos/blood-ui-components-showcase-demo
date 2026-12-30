#!/usr/bin/env bash
# 遇错立即退出，防止带着半成品继续链接
set -euo pipefail

# 定位当前脚本所在目录作为项目根目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# 切换到项目根目录执行构建
cd "$SCRIPT_DIR"

# 定位 blood 编译器（优先使用 PATH 中的 blood，其次 ~/.blood/bin/blood）
BLOOD_BIN="${BLOOD_BIN:-$(command -v blood || printf '%s/.blood/bin/blood' "$HOME")}"
# 定义临时 LLVM IR 导出目录（位于 .blood/ 下，已被 .gitignore 忽略）
IR_DIR="$SCRIPT_DIR/.blood/ir-macos"
# 定义最终可执行文件路径（已被 .gitignore 忽略）
OUT_BIN="$SCRIPT_DIR/blood-ui-showcase"

# 检查编译器是否存在且可执行
if [ ! -x "$BLOOD_BIN" ]; then
  # 打印错误提示并退出
  echo "未找到 blood 编译器: $BLOOD_BIN" >&2
  exit 1
fi

# 清理上一次导出的 IR 目录
rm -rf "$IR_DIR"
# 使用本机 blood 先执行全量静态检查
"$BLOOD_BIN" check --all-errors
# 导出 LLVM IR 分片与 macOS 原生宿主源码
"$BLOOD_BIN" build blood_ui_components_showcase.main --emit ir -o "$IR_DIR"

# 在 macOS 上展开 #embed（兼容 Apple Clang 16.0.0）并跳过预编译 metallib（兼容 Metal 2 AMD GPU）
python3 - "$IR_DIR/native/p0000/mac" <<'PY'
import pathlib, sys

# 读取 macOS 原生宿主源码目录
base = pathlib.Path(sys.argv[1])

# 将二进制文件转成 C 字节数组字面量
def dump_bytes(path: pathlib.Path) -> str:
    return ", ".join(str(b) for b in path.read_bytes())

# 若 shaders_msl.h 包含 #embed，则展开为普通 char 数组
msl_h = base / "shaders_msl.h"
if "#embed" in msl_h.read_text():
    msl_h.write_text(
        "#pragma once\nstatic const char ui_shaders_msl[] = {\n"
        + dump_bytes(base / "ui_types.metal.inc") + ",\n"
        + dump_bytes(base / "shaders.metal.inc") + ",\n0\n};\n"
    )

# 若 shaders_metallib.inc 包含 #embed，则展开为普通 unsigned char 数组
mlib_inc = base / "shaders_metallib.inc"
if "#embed" in mlib_inc.read_text():
    mlib_inc.write_text(
        'static const unsigned char ui_metallib_source_hash[] = "\\x44\\x2d\\xe0\\xc3\\xc7\\x54\\xd5\\x06\\xd5\\xdd\\x08\\x0e\\xeb\\x72\\xa4\\x8e\\x62\\xaf\\x28\\x61\\xfe\\x4a\\xb2\\xef\\x9d\\xf0\\xb7\\x24\\x13\\xaa\\xc7\\x56";\n'
        "static const unsigned char ui_metallib[] = {\n"
        + dump_bytes(base / "shaders.metallib") + "\n};\n"
    )

# 在 open_ui_pipelines 中跳过预编译 metallib，改由本机 Metal 驱动从 MSL 源码编译
metal_m = base / "metal_mac.m"
src = metal_m.read_text()
old = "    if (memcmp(digest, ui_metallib_source_hash, sizeof(digest)) == 0) {"
new = "    if (0 && memcmp(digest, ui_metallib_source_hash, sizeof(digest)) == 0) {"
if old in src:
    metal_m.write_text(src.replace(old, new, 1))
PY

# 进入 IR 导出目录并行编译目标文件
cd "$IR_DIR"
# 创建目标文件存放目录
rm -rf .obj && mkdir -p .obj
# 获取本机 CPU 并发线程数
JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
# 按 MANIFEST.txt 并行编译全部 LLVM IR 分片
sed -n 's/^\([0-9][0-9][0-9][0-9]-[^ ]*\.ll\) [0-9].*/\1/p' MANIFEST.txt \
  | xargs -P "$JOBS" -I {} sh -c 'clang -c -O2 "$1" -o ".obj/$1.o"' _ {}

# 使用 -std=c2x 编译 Wayland 空桩
clang -c -std=c2x -O2 -I native/p0000 native/p0000/linux/wayland_stubs.c -o .obj/native-0001.o
# 使用 ARC 与 -std=c2x 编译 macOS 窗口宿主
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/shell_mac.m -o .obj/native-0002.o
# 使用 ARC 与 -std=c2x 编译 macOS Metal 渲染后端
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/metal_mac.m -o .obj/native-0003.o
# 使用 ARC 与 -std=c2x 编译 macOS 无障碍桥接
clang -c -std=c2x -fobjc-arc -O2 -I native/p0000 -I native/p0000/mac native/p0000/mac/a11y_mac.m -o .obj/native-0004.o

# 链接全部目标文件与 macOS 系统框架生成最终可执行文件
clang --target=x86_64-apple-macosx15.0 -o "$OUT_BIN" .obj/*.o -lm \
  -framework AppKit -framework Metal -framework QuartzCore -framework CoreText \
  -framework CoreGraphics -framework ImageIO -framework UniformTypeIdentifiers \
  -framework Carbon -framework CoreVideo -framework IOSurface

# 输出构建产物路径
echo "已生成: $OUT_BIN"
# 若传入 --run 参数，则构建完成后立即启动应用
if [ "${1:-}" = "--run" ]; then
  exec "$OUT_BIN"
fi
