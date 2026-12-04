# 浏览器工程配置（无需服务器、file:// 可用）

## 0. 为什么不能直接用 ES module

从 `file://` 打开时：

- `<script type="module">` 加载本地 `.js` 会被 CORS 拒绝（origin 为 `null`）
- `fetch('./firmware/app.bin')` 同样被拒

所以：**用 classic script**，把第三方库打成 IIFE 挂到 `window`，固件用 base64 内嵌进 JS。
这样双击 HTML 即可离线运行，也可以原样放到任意 HTTPS 静态托管。

## 1. 打 esptool-js 的 IIFE 包（只在需要网页烧固件时）

```bash
mkdir -p verify && cd verify
npm init -y && npm i esptool-js esbuild
./node_modules/.bin/esbuild node_modules/esptool-js/lib/index.js \
  --bundle --format=iife --global-name=ESPTOOLJS \
  --outfile=vendor.js --log-level=warning
```

产物约 520 KB，暴露 `window.ESPTOOLJS.{ESPLoader, Transport}`。
（`esptool-js` 自带的 `bundle.js` 是 ES module，`file://` 下用不了，必须自己打 IIFE。）

## 2. 固件内嵌成 base64

```python
import base64, json, os
base = ".venv/lib/python3.11/site-packages/pinpong/base"   # 或 pinpong 安装位置
files = {
    "bootloader": ("bootloader_dio_80m.bin", 0x1000),
    "partitions": ("dfrobot.ino.partitions.bin", 0x8000),
    "boot_app0":  ("boot_app0.bin", 0xE000),
    "app":        ("FirmataExpress.HANDPY.2.9.bin", 0x10000),
}
out = {}
for k, (name, addr) in files.items():
    out[k] = {"address": addr, "name": name,
              "b64": base64.b64encode(open(os.path.join(base, name), "rb").read()).decode()}
with open("firmware.js", "w", encoding="utf-8") as f:
    f.write("window.FIRMWARE_IMAGES = " + json.dumps(out) + ";\n")
```

约 445 KB。四个文件必须齐全，`esp_burn` 会一起写。

## 3. 页面引用顺序（classic script）

```html
<script src="assets/vendor.js"></script>
<script src="assets/firmware.js"></script>
<script src="assets/app.js"></script>
```

## 4. 浏览器烧录流程

```js
const { ESPLoader, Transport } = window.ESPTOOLJS;
const transport = new Transport(port, true);
const loader = new ESPLoader({
  transport, baudrate: 115200,
  terminal: { clean() {}, writeLine: log, write: log },   // 进度从这里出来
});

const chip = await loader.main();            // 自动进下载模式、识别芯片
const decode = b64 => Uint8Array.from(atob(b64), c => c.charCodeAt(0));
const fileArray = Object.keys(window.FIRMWARE_IMAGES).map(k => ({
  data: decode(window.FIRMWARE_IMAGES[k].b64),
  address: window.FIRMWARE_IMAGES[k].address,
}));

await loader.writeFlash({
  fileArray, flashMode: 'dio', flashFreq: '80m', flashSize: 'detect',
  eraseAll: false, compress: true,
  reportProgress: (i, written, total) => { /* 进度百分比 */ },
});
await loader.after('hard_reset');
await transport.disconnect();
```

**烧录前**：必须**真正关闭**正在读数据的串口，否则 esptool 会报 `The port is already open`。
关闭要按这个顺序，`close()` 失败必须重试（它常因 reader 锁未释放而被拒绝）：

```js
await reader.cancel();                                // 先让读循环退出
await Promise.race([readLoop, sleep(1500)]);          // 等 finally 里的 releaseLock 执行完
for (let i = 0; i < 12 && (port.readable || port.writable); i++) {
  try { await port.close(); } catch {}
  await sleep(200);
}
// 到这里 port.readable === null 才算关干净
```
**烧录后**：板子重新枚举，用 `navigator.serial.getPorts()` 拿回端口再重新连接。

**安全红线**：只有用户明确确认后才烧录，且必须在 UI 里写清“会覆盖板内现有程序”。

## 5. 串口权限与选择

```js
// 首次：必须由用户手势触发（点击事件里调用）
const port = await navigator.serial.requestPort({
  filters: [{ usbVendorId: 0x10C4 }, { usbVendorId: 0x1A86 }, { usbVendorId: 0x0403 }],
});

// 之后：可免手势复用已授权端口
const ports = await navigator.serial.getPorts();   // 通常返回 1 个
```

权限按 **origin** 记录：同一个文件在 `file://` 与 `http://localhost` 下是不同 origin，需要分别授权。
`file://` 在 Chrome 中属于安全上下文（`isSecureContext === true`），`navigator.serial` 可用。

## 6. 目录模板

```
你的网页/
├── index.html
└── assets/
    ├── app.js
    ├── app.css
    ├── vendor.js       ← 步骤 1（要烧固件才需要）
    └── firmware.js     ← 步骤 2（要烧固件才需要）
```

参考实现：`/Users/xiezuoru/Documents/dsh/web_app/`（光线数据页 + 虚拟掌控板 3D 页）。
