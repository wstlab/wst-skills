# 掌控板协议与烧录参数

全部数值在真实掌控板 **2.0**（ESP32-D0WDQ6 rev1，CP2104/CH9102，8MB Flash）上实测确认。

> ## 掌控板 3.0 是完全不同的东西（不要套用本协议）
>
> 实测 3.0：
>
> | 项目 | 实测值 |
> | --- | --- |
> | 芯片 | ESP32-S3（`machine='labplus_Ledong_v2 with ESP32S3'`） |
> | 固件 | **MicroPython 1.24.1**（不是 Firmata） |
> | USB | 原生 USB，显示为 `USB JTAG/serial debug unit`，端口 `/dev/cu.usbmodem101`，VID `0x303A` |
> | 光线 | `from mpython import *; light.read()` → 浮点，量级约 0–4095 |
> | 屏幕 | **没有 `oled` 对象**（2.0 的 OLED 指令不可用） |
> | 其它 | `sound.read()`、`accelerometer.get_x/y/z()`（单位 g）、`button_a/b.value()`（0=按下） |
>
> 给 3.0 发 `F0 79 F7` 这类二进制命令，会被 Python REPL 当成输入并抛出
> `NameError`/`SyntaxError`，**不会得到任何传感器数据**。
> pinpong 也没有 3.0（S3）固件，网页烧录同样不适用。

## 1. 连接参数

| 项目 | 值 |
| --- | --- |
| 波特率 | 115200，8N1 |
| USB 桥 | CP2104（VID `0x10C4` / PID `0xEA60`）；CH340 为 `0x1A86`，FTDI 为 `0x0403` |
| 固件 | pinpong `FirmataExpress.HANDPY.2.9` |
| 固件查询 | 发 `F0 79 F7`，应答 `F0 79 02 09 F7`（2.9） |
| 开启上报 | 发 `F0 0D 20 01 F7`（一次命令，之后固件主动推送） |

## 2. 传感器上报帧（38 字节，约 18 帧/秒）

```
偏移: 0    1    2   | 3  4 | 5 6 | 7 8 | 9 10 | 11 12 | 13 14 | 15 | 16 17 | 18 19 | 20 21 | ...
内容: F0   0D   0A  | A  B | P   | Y   | T    | H     | O     | 手势| 麦克风 | 光照  | 加速度X
```

> 帧内第 2 字节 `0x0A` 是子消息号，`f[1] === 0x0D && f[2] === 0x0A && f.length === 38` 才处理。

| 字段 | 帧内起始偏移 | 编码 | 说明 |
| --- | --- | --- | --- |
| buttonA | 3 | 1 字节 | 0 松开 / 1 按下 |
| buttonB | 4 | 1 字节 | 同上 |
| touchP | 5 | 7 位×2 | 电容值，**< 50 视为触摸** |
| touchY | 7 | 7 位×2 | 同上 |
| touchT | 9 | 7 位×2 | 同上 |
| touchH | 11 | 7 位×2 | 同上 |
| touchO | 13 | 7 位×2 | 同上 |
| touchN | 15 | 7 位×2 | 同上 |
| gesture | 17 | 1 字节 | 见手势码表 |
| microphone | 18 | 7 位×2 | 声音强度，安静时为 0 |
| lightness | 20 | 7 位×2 | 0–4095（12 位 ADC），P4 板载光线传感器 |
| accX | 22 | 符号 + 7 位×2 | 单位 mg，符号字节非 0 表示负 |
| accY | 25 | 符号 + 7 位×2 | 同上 |
| accZ | 28 | 符号 + 7 位×2 | 平放约 −1000 mg |
| brightness | 31 | 1 字节 | OLED 亮度设置 0–127 |
| millis | 32 | 7 位×5 | 固件开机毫秒数（5 段拼接，可到 2^35） |
| 帧尾 | 37 | — | `F7` |

### 解码函数（7 位小端配对）

```js
const u7 = i => (f[i] & 0x7f) | ((f[i + 1] & 0x7f) << 7);
const s7 = (sign, i) => (f[sign] ? -1 : 1) * u7(i);

// 例：光照、加速度
const light = u7(20);
const ax = s7(22, 23), ay = s7(25, 26), az = s7(28, 29);
const mag = Math.round(Math.hypot(ax, ay, az));   // 静止时应 ≈ 1000 mg
```

> 注意：上面 `f[i]` 是**整帧**（从 `F0` 起算）。若像 pinpong 那样以 `data`（从子消息 `0x0A` 起算）为基准，偏移要全部减 2。

### 手势码

| 值 | 含义 | 值 | 含义 |
| --- | --- | --- | --- |
| 0 | 无 | 6 | 正面朝下 |
| 1 | 朝上 | 7 | 失重 |
| 2 | 朝下 | 8 / 9 / 10 | 3g / 6g / 8g |
| 3 | 向左 | 11 | 摇晃 |
| 4 | 向右 | | |
| 5 | 正面朝上 | | |

## 2.5 OLED 屏幕（4 行 × 16 字符）

屏幕指令同样走 DFROBOT 扩展 sysex，**实测中文正常、行号 1–4**：

| 操作 | 载荷（`F0 0D` 之后） | 说明 |
| --- | --- | --- |
| 第 N 行写文字 | `16 09 <行> <len_hi> <len_lo> <文本字节逐字节 7 位编码>` | len 为 **UTF-8 字节数** |
| 清空第 N 行 | `16 0A <行> <0>` | 行号高位字节固定 0 |

编码方式与其它字段一致：每个字节拆成 `b & 0x7f` 与 `(b >> 7) & 0x7f` 两个字节。
注意 **`16` 和 `09`/`0A` 这两个头字节不参与编码**，只编码 `行号/长度/文本`。

```js
const enc7 = bytes => bytes.flatMap(b => [b & 0x7f, (b >> 7) & 0x7f]);
function oledLineFrame(line, text) {
  const b = [...new TextEncoder().encode(text)];
  const head = [line, (b.length >> 8) & 0xff, b.length & 0xff, ...b];
  return [0xF0, 0x0D, 0x16, 0x09, ...enc7(head), 0xF7];
}
```

已验证的用法（只写两行、放在第 3/4 行，不随数据刷新，不占上报带宽）：

```
（第 1、2 行留空）
FirmataExpress
版本 2.9
```

让使用者一眼看出板子里装的是哪个固件、什么版本。版本用 `F0 79 F7` 查询。

> 限流：整屏刷新别超过 5 次/秒，每次 `清行 + 写字` 是两条命令，过频会挤占传感器上报带宽。
> 固件版本用 `F0 79 F7` 查询，应答 `F0 79 <major> <minor> F7`。

## 3. 烧录镜像（esptool，浏览器内同样适用）

| 文件 | 地址 | 大小 |
| --- | --- | --- |
| `bootloader_dio_80m.bin` | `0x1000` | 15360 B |
| `dfrobot.ino.partitions.bin` | `0x8000` | 3072 B |
| `boot_app0.bin` | `0xE000` | 8192 B |
| `FirmataExpress.HANDPY.2.9.bin` | `0x10000` | 306848 B |

参数：`flashMode: 'dio'`、`flashFreq: '80m'`、`flashSize: 'detect'`（实测自动检测为 **8MB**，不要写死 4MB）、`eraseAll: false`、`compress: true`。写入约 17 秒。

首次同步可能报 `Serial data stream stopped: Possible serial noise or corruption`，esptool-js 会自动重试一次即成功——不要因此判定失败。

## 4. 设备识别信息（实测）

```
Chip:      ESP32-D0WDQ6 (revision 1)
Crystal:   40MHz
MAC:       24:6f:28:88:76:f4
Flash:     8MB
```
