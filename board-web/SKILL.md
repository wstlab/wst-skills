---
name: board-web
description: 用掌控板 2.0（ESP32 + pinpong 固件）通过浏览器 Web Serial 实时驱动网页元素——网页直接读板载光线/声音/加速度/触摸/按键，板子反过来控制页面里的 3D 模型、图表、动画。核心组件 BoardLink 封装了连接、固件检测、写入询问与断线重连，另含协议字段表、浏览器烧录方案与离线验证方法。
whenToUse: 当需求是“用掌控板 2.0 控制网页”“把板子数据实时显示到网页”“网页显示虚拟掌控板/3D 姿态”“做一个数字化科学实验网页”时使用。也适用于排查掌控板在浏览器里连上却收不到数据、或网页写入固件失败的问题。
metadata:
  version: 2.2.0
  updated: 2026-12-04
  verified-on: 掌控板 2.0（ESP32-D0WDQ6 / CP2104 与 CH9102 / 8MB Flash）
  supported: 仅掌控板 2.0（pinpong 固件 FirmataExpress 2.x）
  not-supported: 掌控板 3.0（ESP32-S3 + MicroPython，协议不同）
  requires: 桌面版 Chrome 或 Edge（Web Serial）
---

# 掌控板互动网页（仅限 掌控板 2.0）

> ## ⚠️ 兼容性边界（先读这一段）
>
> **本技能只适用于掌控板 2.0**（经典 ESP32 + pinpong 固件 `FirmataExpress 2.x`）。
>
> **掌控板 3.0 不兼容。** 实测 3.0 是 **ESP32-S3 + MicroPython 1.24.1**
> （`machine='labplus_Ledong_v2 with ESP32S3'`，USB 显示为 `USB JTAG/serial debug unit`，
> 端口形如 `/dev/cu.usbmodem101`，VID `0x303A`）：
>
> - 它跑的是 **Python REPL**，二进制 Firmata 命令会被当成代码输入并报 `NameError`
> - 光线用 `from mpython import *; light.read()`，返回浮点（量级约 0–4095），**没有 `oled` 对象**
> - pinpong 只提供 HANDPY **2.x** 固件，**没有 3.0（S3）版本**，网页烧录也不适用
>
> 因此：**遇到 3.0 应当明确告知用户不支持**，不要尝试兼容或烧录，
> 否则可能把板子刷成无法启动。页面里也必须标注"仅支持掌控板 2.0"。

**核心结论：不需要任何本地服务器。** 静态 HTML + 几个 classic script，双击用 Chrome/Edge 打开就能连板子、读数据、写固件。

赶时间就这样起步（**离线烧录用开箱即用，不需要 Python / npm**）：

```bash
cp ~/.dsh/skills/board-web/templates/{minimal.html,board-link.js,flash.js} ./
mkdir -p assets && cp ~/.dsh/skills/board-web/assets/*.js assets/
# minimal.html 改名为 index.html，双击用 Chrome 打开
```

## 一、先确认三件事

1. **浏览器**：只有桌面版 Chrome / Edge 有 Web Serial。Safari、Firefox、手机都不行——页面必须检测 `'serial' in navigator` 并降级（演示数据）。
2. **串口独占**：浏览器占用时，mPython、串口助手、pyserial 全部连不上。
3. **固件**：需要 pinpong 的 `FirmataExpress.HANDPY.2.9`（2.0 专用）。空板或 mPython 用户程序时，串口能开但收不到数据——由下面这个组件自动处理。

## 二、核心组件：BoardLink

`templates/board-link.js` 是交互网页的核心。一次 `connect()` 完成
「选串口 → 等启动 → 开上报 → 读数据 → 查固件版本」，并在读不到数据时
**自动询问是否写入固件**，写完整好再连回来。

```html
<!-- assets/ 已预置：esptool-js 与 固件 base64，离线可用 -->
<script src="assets/vendor.js"></script>
<script src="assets/firmware.js"></script>
<script src="flash.js"></script>
<script src="board-link.js"></script>
```

```js
const link = await BoardLink.connect({
  onFrame:   f => render(f),                       // 每帧数据
  onStatus:  (name, info) => setStatus(name, info), // 状态机，见下
  onLog:     (msg, kind) => log(msg, kind),
  onVersion: v => showFirmware(v),                 // { name:'FirmataExpress', major, minor, text }
  // 可选：
  // confirmFlash: async info => true,   // 自定义确认框；默认 window.confirm
  // autoPrompt: false,                  // 只检测、不弹窗（自己决定何时烧）
  // noDataMs: 6000,                     // 判定“读不到数据”的时间
});

link.disconnect();   // 断开
link.flash();        // 手动重写固件（会先问一次）
link.version; link.frames; link.port;
```

`onFrame` 回调的对象（已解析好，不用再碰字节）：

```
{ light, percent, mic, gesture,
  touch: { P, Y, T, H, O, N },
  buttons: { a, b },
  ax, ay, az,            // mg
  brightness, millis }
```

**状态机**：页面只需按状态切 UI。

| 状态 | 含义 | 页面该做什么 |
| --- | --- | --- |
| `connecting` | 正在打开串口、等板子启动 | 显示"连接中" |
| `ready` | 已收到有效帧 | 开始渲染数据 |
| `no-data` | 串口开了但 6 秒没帧 | 提示原因（0 字节 / 有字节解析不出） |
| `flashing` | 正在写入固件，`info.progress` 为进度 | 显示进度条 |
| `reconnecting` | 写入完成，等待板子重新枚举 | 显示等待 |
| `error` | 失败，`info.message` 为原因 | 提示重试 |

### 组件内部已经处理掉的四个坑

1. **DTR 复位**：打开串口会让板子复位，必须等到 800ms 后再发命令，并**重试 8 次**——单发一次必丢。
2. **判定时机**：6 秒无数据才判定固件不可用；一旦收到帧立即取消计时（不要固定等）。
3. **烧录前释放端口**：`close()` 常因 reader 锁未释放被拒绝，必须
   `await reader.cancel()` → `await 读循环退出` → **重试 close 直到 `port.readable === null`**，
   否则 esptool 会报 `The port is already open`。
4. **烧录后重连**：板子重新枚举需要时间，轮询 `getPorts()` 并重试 3 次。

## 三、数据从哪来

一条命令开启上报后，固件以 **约 18 帧/秒** 推送 **38 字节**固定帧：

```
F0 0D 0A | ……34 字节…… | F7
```

光照在帧内第 20/21 字节。**完整字段偏移表见 `references/protocol.md`**。

要点：

- 帧长必须 `=== 38`，且 `f[1] === 0x0D && f[2] === 0x0A`
- 数值都是「7 位小端配对」：`(a & 0x7f) | ((b & 0x7f) << 7)`
- 触摸焊盘**小于 50 视为触摸**
- 加速度单位 **mg**，平放时 Z 轴约 −1000mg，正好 1g —— 这是最好用的解析自检

## 四、页面组织（file:// 也能用）

```
网页目录/
├── index.html          classic script，不要用 type="module"
├── board-link.js       核心组件
├── flash.js            烧录模块（可选）
├── vendor.js           esptool-js 的 IIFE 包（可选）
├── firmware.js         固件 base64（可选）
└── app.js / app.css    页面自己的逻辑
```

**为什么不用 ES module**：`file://` 下 `type="module"` 和 `fetch()` 读本地文件都被 CORS 拦死。classic script + IIFE 包 + base64 内嵌才是真正"双击即用"。打包命令见 `references/browser-setup.md`。

## 五、把数据映射到页面元素

| 需求 | 做法 |
| --- | --- |
| 数值/图表 | Canvas 手绘折线，每帧 push，rAF 重绘 |
| 状态指示 | 改 SVG 的 `fill`/`opacity`/`transform` |
| 3D 效果 | CSS 3D：`perspective` 容器 + `preserve-3d`，加速度算 `rotateX/rotateY` |

**加速度 → 姿态角**（已验证）：

```js
const tX = Math.asin(clamp(-ay / 1000, -1, 1)) * 180 / Math.PI;  // 前后倾
const tY = Math.asin(clamp(ax / 1000, -1, 1)) * 180 / Math.PI;   // 左右倾
// 低通平滑：angle += (target - angle) * 0.18
```

**屏幕显示固件信息**（第 3/4 行，不占上报带宽）：见 `references/protocol.md` 的 OLED 一节。

## 六、自动检测与烧录的边界

- 只在「串口打开、但读不到帧」时提议，**不是一打开页面就烧**
- 必须用户确认，UI 写明"会覆盖板内现有程序"
- 烧录前必须真正释放端口（组件已处理）
- 没有 `flash.js` 时组件仍可工作：只提示"缺少烧录资源"，不影响读数据

## 七、没有硬件也要能验证

写代码阶段别干等硬件：注入假串口回放合成帧，验证解码、图表、3D、以及"无数据→询问"的整条链路。
注入脚本见 `references/verification.md`。

完整成品参考（双样式 3D 虚拟掌控板 + 网页烧固件）：`/Users/xiezuoru/Documents/dsh/web_app/`。

## 八、交付前自查

- [ ] 无数据时 6 秒后给出**可操作**的提示（0 字节 / 有字节解析不出，要区分）
- [ ] `'serial' in navigator` 为 false 时不禁用整页，仍能演示
- [ ] 断开/关页面时释放 reader 与 port（`bridgeLink.disconnect()` 已处理）
- [ ] 烧录前二次确认；先检测再提议，不要自动开烧
- [ ] 关键数值标注量纲（光照 0–4095、加速度 mg、触摸 <50）
- [ ] 页面挂上 `window.addEventListener('error', …)`，否则事件里的异常会静默消失

## 参考文件

| 文件 | 内容 |
| --- | --- |
| `templates/board-link.js` | **核心组件**：连接 + 固件检测 + 询问写入 + 重连 + 帧解析 |
| `templates/flash.js` | 烧录模块：`BoardFlash.probe()` / `.flash()` |
| `templates/minimal.html` | 用核心组件写成的最小页面（可直接改） |
| `templates/README.md` | 模板改法、可替换点、常见改造方向 |
| `assets/vendor.js` | 预置的 esptool-js（512 KB），离线烧录用 |
| `assets/firmware.js` | 预置的 pinpong 2.9 固件 base64（435 KB），离线烧录用 |
| `tools/prepare-flash-assets.sh` | 需要升级固件时才用：重新生成上面两个文件 |
| `references/protocol.md` | 38 字节帧字段表、手势码、OLED 指令、烧录地址 |
| `references/browser-setup.md` | 打包 esptool-js、内嵌固件、file:// 限制、端口释放 |
| `references/verification.md` | 假串口注入、界面静默失败排查、真机排查顺序 |
