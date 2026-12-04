# 验证方法（没有硬件也能推进）

## 0. 先验证核心组件的状态机

页面里 `BoardLink.connect()` 的 `onStatus` 会依次给出
`connecting → ready`，或 `connecting → no-data → flashing → reconnecting → ready`。
用下面的假串口分别跑 `mode=data` 和 `mode=silent`，就能在没有硬件时确认两条路径都通：

```js
// 假串口：mode=data 时持续吐帧；mode=silent 时什么都不发
const MODE = new URLSearchParams(location.search).get('mode') || 'data';
```

判别标准：

- 有数据：状态停在 `ready`，`onFrame` 收到帧
- 无数据：6 秒后进 `no-data` → 弹出询问 → 同意后进 `flashing`，
  串口日志应为 `open → close → open`（先释放再交给 esptool）

## 1. 用假串口跑通全链路（推荐先做这个）

在浏览器控制台或通过 CDP 注入下面这段，把 `navigator.serial` 换成一个会播放合成帧的假端口，
然后照常点“连接”——解码、图表、3D 姿态、统计全都会动起来，**不需要板子**。

```js
(() => {
  const makeFrame = light => {
    const f = new Uint8Array(38);
    f[0] = 0xF0; f[1] = 0x0D; f[2] = 0x0A;
    f[3] = 0; f[4] = 0;                       // 按键 A/B
    f[20] = light & 0x7F; f[21] = (light >> 7) & 0x7F;   // 光照
    f[28] = 1; f[29] = 232; f[30] = 3;        // accZ ≈ -1000mg（平放）
    f[37] = 0xF7;
    return f;
  };
  let light = 1200;
  const fakePort = {
    getInfo: () => ({ usbVendorId: 0x10C4, usbProductId: 0xEA60 }),
    open: async () => {}, close: async () => {}, setSignals: async () => {},
    get writable() {
      return { getWriter: () => ({
        write: async () => { light = 200 + Math.random() * 3800; },
        releaseLock() {}, close: async () => {},
      }), releaseLock() {} };
    },
    get readable() {
      return { getReader: () => ({
        read: () => new Promise(r => setTimeout(
          () => r({ value: makeFrame(Math.round(light)), done: false }), 55)),
        releaseLock() {}, cancel: async () => {},
      }) };
    },
  };
  Object.defineProperty(navigator, 'serial', {
    configurable: true,
    value: { getPorts: async () => [fakePort], requestPort: async () => fakePort,
             addEventListener() {}, removeEventListener() {} },
  });
})();
```

验证要点：帧率应约 18 帧/秒（假口 55ms 一帧≈18），光照百分比与原始值一致，
加速度合值应显示 1000 mg（1.00 g）——**如果显示成 19 g 之类，说明字节偏移错位了**。

## 2. 无头浏览器截图核对界面

```bash
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=old \
  --disable-gpu --hide-scrollbars --window-size=1100,913 \
  --screenshot=/tmp/shot.png --virtual-time-budget=4000 "file:///path/index.html"
```

- 需要先注入假串口/触发演示模式时，用 CDP：`--remote-debugging-port` + `Runtime.evaluate`
- **带 SSE 长连接的页面**别用 `--virtual-time-budget`（会一直等），改用不带该参数直接截图
- 页面里留个调试钩子会更省事，例如 `window.__board3d = { setStyle, setView, press }`

## 2.5 按钮点了没反应？先抓未捕获异常

最容易漏的一类 bug：事件处理里访问了不存在的元素属性（如 `el.flashMask` 而实际定义是 `el.mask`），
抛出 `TypeError` 被浏览器吞掉，**界面毫无反应**，看起来像"按钮坏了"。

排查与预防：

```js
// 页面开头就挂上，异常会出现在日志区，而不是只烂在控制台
window.addEventListener('error', e => log('脚本错误：' + e.message, 'err'));
window.addEventListener('unhandledrejection', e => log('未处理异常：' + (e.reason && e.reason.message), 'err'));
```

静态自查：把 `el.xxx` 的引用与 `const el = {...}` 的键比对，把 `$('id')` 与 HTML 的 `id="..."` 比对。
本次就是靠这套自查发现的。

## 3. 真机排查顺序（连上但没数据时）

按顺序看，能一步定位：

1. **日志显示 0 字节** → 板子不发数据：固件不是 pinpong（mPython 用户程序），或板子没在运行 → 烧固件
2. **有字节但解析不出** → 帧格式不符：确认帧长 38、`f[1]===0x0D`、`f[2]===0x0A`；打印前 40 字节 hex 核对
3. **连接后立刻没数据、过几秒才有** → 正常，DTR 复位导致板子在重启
4. **提示端口被占用** → 关掉 mPython / 串口助手 / 上一个没退出的进程
5. **`requestPort` 看不到设备** → 换数据线（很多线只能充电）、换 USB 口；或加/去掉 `filters` 试试

命令行侧可以用 Python 交叉验证（排除浏览器因素）：

```bash
.venv/bin/python light_serial_sender.py --list-ports   # 看系统认不认板子
```

## 4. 真实数据抓帧（确认字段）

用 pyserial 直接读、打印 hex，再对着 decode 结果验算：

```python
import serial, time
s = serial.Serial("/dev/cu.usbserial-XXXX", 115200, timeout=0.2)
s.dtr = False; s.rts = False; time.sleep(0.8); s.reset_input_buffer()
s.write(bytes([0xF0, 0x0D, 0x20, 0x01, 0xF7]))
buf = b""
t0 = time.time()
while time.time() - t0 < 3: buf += s.read(4096)
s.close()
# 按 F0..F7 切帧，挑长度 38 且 f[1]==0x0D 的
```

正常输出形如：`f00d0a0000480051...f7`，光照在 `f[20..21]`。
