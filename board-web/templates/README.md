# 模板使用说明

## 文件

| 文件 | 用途 |
| --- | --- |
| `board-link.js` | **核心组件**：连接、固件检测、询问写入、重连、帧解析 |
| `flash.js` | 烧录模块（`BoardFlash.probe/flash`），被 board-link 调用 |
| `minimal.html` | 用核心组件写成的最小页面，直接改这个 |

## 最快起步（离线烧录开箱可用）

```bash
cp board-link.js flash.js minimal.html ./    # minimal.html 改名为 index.html
mkdir -p assets && cp ../assets/*.js assets/ # esptool + 固件，已预置在技能里
```

**不需要安装 Python 或 npm** —— `assets/vendor.js`（esptool）和 `assets/firmware.js`（固件）已随技能打包。

页面里的核心代码只有一段：

```js
const link = await BoardLink.connect({
  onFrame: f => render(f),
  onStatus: (name, info) => setStatus(name, info),
  onLog: (msg, kind) => log(msg, kind),
  onVersion: v => showFirmware(v),
});
```

## 三个可替换点

| 位置 | 现在 | 换成 |
| --- | --- | --- |
| `.stage` / `.board` | 一块 CSS 3D 卡片 | 你的 3D 模型、示意图、虚拟设备 |
| `.card` 里的 `.kv` | 8 行数值 | 你的仪表盘、进度条、状态灯 |
| `onFrame(f)` 里的赋值 | 更新这些元素 | 你要驱动的任何元素 |

`f` 里已经有：`light percent mic gesture touch{P..N} buttons{a,b} ax ay az brightness millis`。

## 网页烧固件

`assets/` 里已有现成资源，页面按顺序引入即可：

```
vendor.js → firmware.js → flash.js → board-link.js
```

组件会自动做"检测不到就去问、问完就烧、烧完重连"，页面不用写这段逻辑。

只有想**更新固件版本**时才需要跑 `tools/prepare-flash-assets.sh`（那需要本机有 pinpong + npm）。

## 常见改造方向

- **控制动画**：`f.percent` 映射到透明度/渐变/粒子数
- **虚拟仪表**：SVG 指针 `transform: rotate(${f.percent * 1.8 - 90}deg)`
- **游戏输入**：A/B 当动作键，触摸焊盘当方向键，倾斜控制平衡
- **多传感器实验**：加速度做波形、声音做频谱
