---
name: board-web
description: 用掌控板（mPython 2.0）通过浏览器 Web Serial 实时驱动网页元素——网页直接读板载光线/声音/加速度/触摸/按键，板子反过来控制页面里的 3D 模型、图表、动画。包含固件烧录、协议解析、DTR 复位坑、file:// 限制的已验证解法。
whenToUse: 当需求是“用掌控板控制网页”“把板子数据实时显示到网页”“网页显示虚拟掌控板/3D 姿态”“做一个数字化科学实验网页”时使用。也适用于排查掌控板在浏览器里连上却收不到数据的问题。
metadata:
  version: 1.0.0
  updated: 2026-12-04
  verified-on: 掌控板 2.0（ESP32-D0WDQ6 / CP2104 / 8MB Flash）
  requires: 桌面版 Chrome 或 Edge（Web Serial）
---

# 掌控板互动网页

**核心结论：不需要任何本地服务器。** 一个静态 HTML + 三个资源文件，双击用 Chrome/Edge 打开就能连板子、读数据、甚至烧固件。

本技能记录的是在真实掌控板 2.0 上验证过的做法，直接照做即可，不要重新摸索。
赶时间就 `cp templates/minimal.html ./index.html`，改成自己要驱动的元素。

## 一、先确认三件事

1. **浏览器**：只有桌面版 Chrome / Edge 有 Web Serial。Safari、Firefox、手机都不行——页面必须检测 `'serial' in navigator` 并给出降级提示（演示数据模式）。
2. **串口独占**：浏览器占用串口时，mPython、串口助手、Python 的 pyserial 全都连不上。动手前先关掉。
3. **板子里是什么固件**：需要 pinpong 的 `FirmataExpress.HANDPY.2.9`。若是空板或 mPython 用户程序，串口能开但收不到数据——这时要么用网页直接烧录（见 `references/browser-setup.md`），要么先用 mPython 烧好。

## 二、连接流程（照抄，顺序不能变）

```js
const port = await navigator.serial.requestPort({
  filters: [{ usbVendorId: 0x10C4 }, { usbVendorId: 0x1A86 }, { usbVendorId: 0x0403 }],
});
await port.open({ baudRate: 115200 });
try { await port.setSignals({ dataTerminalReady: false, requestToSend: false }); } catch {}
// ★ 关键：打开串口会拉 DTR 让板子复位重启，必须等它启动
await sleep(800);

// 先开始读，再发命令，避免漏掉启动期间的数据
const reader = port.readable.getReader();
// ...读循环 + 帧解析...

// ★ 关键：命令要反复发，单次发会丢
const writer = port.writable.getWriter();
for (let i = 0; i < 8 && !gotData; i++) {
  await sleep(600);
  if (i === 0) { await writer.write(new Uint8Array([0xF0, 0x79, 0xF7])); await sleep(150); }
  await writer.write(new Uint8Array([0xF0, 0x0D, 0x20, 0x01, 0xF7]));  // 开启板载传感器上报
}
writer.releaseLock();
```

**这条坑我们踩过两次**：不等 800ms、只发一次命令，结果是“串口打开了但 3 秒内一条数据都没有”，误判成固件不对。

## 三、数据从哪来

一条命令开启上报后，固件以 **约 18 帧/秒** 推送 **38 字节** 固定帧：

```
F0 0D 0A | ……34 字节…… | F7
```

帧内第 20/21 字节就是光照值。**完整字段偏移表见 `references/protocol.md`**，里面有光线、声音、加速度三轴、6 个触摸焊盘、A/B 按键、手势、OLED 亮度、运行时间。

判定要点：

- 帧长必须 `=== 38`，且 `f[1] === 0x0D && f[2] === 0x0A`，否则丢弃
- 数值都是「7 位小端配对」：`(a & 0x7f) | ((b & 0x7f) << 7)`
- 触摸焊盘**小于 50 视为触摸**（值越小越接近）
- 加速度单位是 **mg**，平放时 Z 轴约 −1000mg，正好是 1g，可用来验证解析是否正确

## 四、页面组织（file:// 也能用）

```
网页目录/
├── index.html          页面结构（classic script，不要用 type="module"）
├── assets/app.js       串口 + 协议解析 + DOM/SVG 更新
├── assets/app.css
├── assets/vendor.js    esptool-js 的 IIFE 包（只有要烧固件才需要）
└── assets/firmware.js  固件 base64（只有要烧固件才需要）
```

**为什么不用 ES module**：`file://` 下 `<script type="module">` 和 `fetch()` 读本地文件都会被 CORS 拦死；classic script + IIFE 包 + base64 内嵌才是真正“双击即用”。具体打包命令见 `references/browser-setup.md`。

## 五、把数据映射到页面元素

最省事的三条路，按需求选：

| 需求 | 做法 |
| --- | --- |
| 数值/图表 | Canvas 手绘折线（无需图表库），每帧 push 数据点，rAF 里重绘 |
| 状态指示 | 换 SVG 的 `fill`/`opacity`/`transform`，比改 DOM 结构稳 |
| 3D 效果 | CSS 3D：`perspective` 容器 + `transform-style: preserve-3d`，用加速度算 `rotateX/rotateY`，视觉厚度用 6 个面拼 |

**加速度 → 姿态角**（已验证可用）：

```js
const tX = Math.asin(clamp(-ay / 1000, -1, 1)) * 180 / Math.PI;  // 前后倾
const tY = Math.asin(clamp(ax / 1000, -1, 1)) * 180 / Math.PI;   // 左右倾
// 低通平滑后再写进 transform，避免抖动：angle += (target - angle) * 0.18
```

## 六、直接复制模板开工

`templates/minimal.html` 是**单文件最小模板**（约 260 行，无依赖）：连板子 → 读全部字段 →
数值面板 + CSS 3D 倾斜 + 演示自测。三个关键段落（连接时序、帧解析、演示）已验证可直接复用。

```bash
cp ~/.dsh/skills/board-web/templates/minimal.html ./index.html
```

改法见 `templates/README.md`：替换 `.stage` 的 3D 部分、`.card` 的数值区，并在
`handleFrame()` 里把赋值换成你要驱动的元素。先点「演示数据」确认界面没改坏，再连真机。

更完整的成品参考（双样式 3D 虚拟掌控板 + 网页烧固件）在本机：
`/Users/xiezuoru/Documents/dsh/web_app/`。

## 七、没有硬件也要能验证

写代码阶段别干等硬件。在浏览器控制台注入一个假串口，回放合成帧，就能验证解码、图表、3D 姿态全链路。注入脚本见 `references/verification.md`。

## 八、交付前自查

- [ ] 无数据时 6 秒后给出**可操作**的提示（0 字节 / 有字节解析不出，要区分开）
- [ ] `'serial' in navigator` 为 false 时不禁用整页，仍能演示
- [ ] 断开/关闭页面时释放 reader 与 port，否则下次连不上
- [ ] 烧录前必须**二次确认**并提示会覆盖板内程序
- [ ] 关键数值（光照 0–4095、加速度 mg、触摸 <50）在页面或文档里标注量纲
