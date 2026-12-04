#!/usr/bin/env bash
# 一键准备网页烧录所需资源：assets/vendor.js + assets/firmware.js
#
# 用法：
#   ./tools/prepare-flash-assets.sh [输出目录]      # 默认输出到 ./assets
#
# 依赖：node + npm（打 esptool-js），python + pinpong（取固件 bin）
# 说明：固件不随技能分发，从本机已安装的 pinpong 里复制，避免版权与体积问题。
set -euo pipefail

OUT="${1:-assets}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"   # 转成绝对路径，后面会 cd 到临时目录

echo "==> 1/2 打包 esptool-js（IIFE，file:// 可用）"
cd "$TMP"
npm init -y >/dev/null 2>&1
npm i --no-audit --no-fund esptool-js esbuild >/dev/null 2>&1
./node_modules/.bin/esbuild node_modules/esptool-js/lib/index.js \
  --bundle --format=iife --global-name=ESPTOOLJS \
  --outfile="$OUT/vendor.js" --log-level=warning
echo "    vendor.js  $(du -h "$OUT/vendor.js" | cut -f1)"

echo "==> 2/2 内嵌 pinpong 固件（base64）"
PY="${PYTHON:-}"
if [ -z "$PY" ]; then
  for c in .venv/bin/python python3 python; do
    if command -v "$c" >/dev/null 2>&1 && "$c" -c "import pinpong" >/dev/null 2>&1; then
      PY="$c"; break
    fi
  done
fi

if [ -z "$PY" ]; then
  echo "!! 找不到已安装 pinpong 的 python。" >&2
  echo "   请先 pip install pinpong，或用 PYTHON=/path/to/python 指定解释器。" >&2
  exit 1
fi

"$PY" - "$OUT" <<'PYEOF'
import base64, json, os, sys
import pinpong

out_dir = sys.argv[1]
base = os.path.join(os.path.dirname(pinpong.__file__), "base")
files = {
    "bootloader": ("bootloader_dio_80m.bin", 0x1000),
    "partitions": ("dfrobot.ino.partitions.bin", 0x8000),
    "boot_app0":  ("boot_app0.bin", 0xE000),
    "app":        ("FirmataExpress.HANDPY.2.9.bin", 0x10000),
}
data = {}
for key, (name, addr) in files.items():
    path = os.path.join(base, name)
    if not os.path.exists(path):
        sys.exit(f"缺少固件文件：{path}")
    with open(path, "rb") as f:
        data[key] = {"address": addr, "name": name,
                     "b64": base64.b64encode(f.read()).decode()}

import datetime
try:
    import importlib.metadata as md
    pv = md.version("pinpong")
except Exception:
    pv = "unknown"

header = (
    "// pinpong 固件 FirmataExpress.HANDPY.2.9（base64 内嵌，离线可烧录）\n"
    "// 来源：pinpong %s 包内的 4 个镜像；生成日期 %s\n"
    "// 适用：掌控板 2.0（ESP32）。掌控板 3.0 为 ESP32-S3 + MicroPython，不可使用本固件。\n"
    % (pv, datetime.date.today().isoformat())
)
with open(os.path.join(out_dir, "firmware.js"), "w", encoding="utf-8") as f:
    f.write(header)
    f.write("window.FIRMWARE_IMAGES = ")
    json.dump(data, f)
    f.write(";\n")
print("    firmware.js  %d KB" % (os.path.getsize(os.path.join(out_dir, "firmware.js")) // 1024))
PYEOF

echo
echo "完成。页面引入顺序（必须是 classic script）："
echo '  <script src="vendor.js"></script>'
echo '  <script src="firmware.js"></script>'
echo '  <script src="flash.js"></script>'
echo
echo "然后："
echo "  const ok = await BoardFlash.probe(port);"
echo "  if (!ok && confirm('写入固件会覆盖板内程序，继续？')) await BoardFlash.flash(port);"
