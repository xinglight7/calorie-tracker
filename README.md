<div align="center">

<img src="docs/assets/icon.svg" width="112" alt="热量账本图标" />

# 热量账本 · Calorie Tracker

离线、无账号、无广告的 Android 个人热量与体重记录工具。

<a href="https://github.com/xinglight7/calorie-tracker/releases/download/latest-apk/calorie-tracker.apk">
  <img src="https://img.shields.io/badge/%E7%AB%8B%E5%8D%B3%E4%B8%8B%E8%BD%BD-Android_APK-4ADE80?style=for-the-badge&amp;logo=android&amp;logoColor=07100A" alt="立即下载 Android APK" height="46" />
</a>

[项目展示页](https://xinglight7.github.io/calorie-tracker/) ·
[下载页面](https://github.com/xinglight7/calorie-tracker/releases/tag/latest-apk) ·
[源码](app/src/main) ·
[构建说明](#构建)

</div>

一个只为自己用的 Android 热量记账 App。固定食物清单勾选 + 自定义运动勾选 + 代谢缺口计算 + 体重日历。

无账号、无联网、无广告。所有数据只存在本机。

## 下载与安装

[**下载最新版 Android 安装包 →**](https://github.com/xinglight7/calorie-tracker/releases/download/latest-apk/calorie-tracker.apk)

固定下载地址：

```text
https://github.com/xinglight7/calorie-tracker/releases/download/latest-apk/calorie-tracker.apk
```

**系统要求：** Android 7.0（API 24）或更高版本。

1. 在手机上点击上面的下载按钮，等待 `calorie-tracker.apk` 下载完成。
2. 打开下载文件；若系统提示“禁止安装未知应用”，按提示允许当前浏览器或文件管理器安装。
3. 完成安装后打开“热量账本”，无需注册或登录。

> 当前安装包由 GitHub Actions 自动构建。仓库没有配置正式签名密钥时，会使用自动生成的
> CI 签名，日常侧载安装不受影响。如果手机里已经安装过其他签名的同一应用，请先导出备份并
> 卸载旧版本，再安装新包。

## 功能

**饮食页** — 每项食物一行，点击方框打勾即可记录。吃 2 个鸡蛋就按 `+` 变 2 份。实时算出：

- 毛摄入热量
- 蛋白热效应（从毛摄入里扣除，默认 25%，可调）
- 净摄入 = 毛摄入 − 蛋白热效应
- 蛋白 / 碳水 / 脂肪 三个克数

**运动页** — 每项运动可勾选、可当场改分钟数，按 MET 公式换算大卡：

```
消耗 kcal = MET × 3.5 × 体重kg ÷ 200 × 分钟
```

**热量缺口**

```
总消耗 = 基础代谢 × 活动系数 + 运动消耗
缺口   = 总消耗 − 净摄入
基础代谢 = Mifflin-St Jeor（体重取「当天或之前最近一条」记录）
```

体重取「最近一条」而不是固定值，所以掉秤之后基础代谢会自动下调，不会一直虚算偏高。

**活动系数不含刻意运动** —— 这是刻意的设计。市面上的「1.55 中度活动」通常已包含一定运动量，若再叠加运动记录会重复计算，导致缺口虚高、以为自己吃得不够。

**体重页** — 日历显示每日体重，带 30 天曲线、7 日均值、30 天变化量。

单日体重受水分、盐分、排便影响，波动 0.5–1kg 属正常。看趋势而非单日数值。

**设置页** — 性别 / 年龄 / 身高 / 体重 / 活动系数 / 目标缺口；食物与运动清单增删改；批量导入；数据导出与导入备份。

## 技术栈

- 原生 Android（Java，无第三方依赖，无 Gradle 插件依赖）
- UI 用 HTML/CSS/JS 渲染，装在 `assets/` 里，由 `WebView` 加载
- 数据存 `localStorage`，`WebView` 开启 `DomStorage`

## 为什么用 WebView 而不是原生布局

界面逻辑（清单勾选、实时计算、日历）用 HTML 写迭代快得多，且同一份 `app/src/main/assets/index.html` 也可以直接在浏览器里打开调试。代价是需要自己处理 `WebView` 的时区、本地存储、安全区和文件选择等边界。

## 关键实现细节

### 1. 用 https 假域名承载本地资源

`MainActivity` 拦截 `https://appassets.local/` 的请求，从 `assets/` 返回文件：

```java
if (!url.startsWith("https://" + HOST + "/")) return null;
InputStream in = getAssets().open(path);
```

**为什么不用 `file://`**：现代 WebView 里 `file://` 是不透明 origin，`localStorage` 可能无法持久化，重启 App 数据就没了。给它一个稳定的 https origin 才有可靠的存储。

### 2. 时区：日期必须由原生侧提供

`new Date()` 在 WebView 中取的是**设备时区**，但设备时区可能与进程环境不一致（曾在 UTC 环境下出现日期比实际早一天，导致早上称的体重记到前一天）。

解法：原生侧用 `Calendar` 取本地日期，注入到页面：

```java
String inject = "<script>window.NATIVE_TODAY=" + jsStr(localToday()) + ";...</script>";
```

前端优先使用它：

```js
const todayStr = () => {
  if (window.NATIVE_TODAY && /^\d{4}-\d{2}-\d{2}$/.test(window.NATIVE_TODAY)) return window.NATIVE_TODAY;
  return ymd(new Date());
};
```

这段逻辑在 `index.html` 中，不依赖 `NATIVE_TODAY` 也能工作（比如直接在浏览器打开 `app/src/main/assets/index.html`）。

### 3. 资源白名单

`isAllowed()` 只放行 `index.html`、`manifest.webmanifest`、`icon.svg`，并拒绝含 `..` 或绝对路径的请求，防止路径穿越。

## 目录结构

```
app/src/main/
├── AndroidManifest.xml
├── java/com/dsh/calorietracker/MainActivity.java
├── assets/
│   ├── index.html            # 全部界面与逻辑
│   └── icon.svg
└── res/
    ├── mipmap-*/ic_launcher.png
    └── values/{strings,styles}.xml
docs/                         # GitHub Pages 项目展示页
├── index.html
├── style.css
└── assets/icon.svg
.github/workflows/build.yml   # APK 构建工作流
build-apk.sh                  # 无 Gradle 的命令行构建
```

## 构建

### 方式 A：命令行构建脚本（推荐）

仓库当前没有附带 Gradle Wrapper。最简单的方式是使用 `build-apk.sh`，
需要：

- JDK 17
- Android SDK `build-tools`（aapt2 / zipalign / apksigner）与 `platforms/android-34`

```bash
export ANDROID_HOME=/path/to/sdk
./build-apk.sh
```

### 方式 B：Gradle

如果本机已安装 Gradle 8.7+，可在仓库根目录运行：

```bash
gradle :app:assembleDebug
```

注意：**Google 提供的 `aapt2` 与 `zipalign` 只有 x86_64 版本**。在 arm64 机器上构建需要 `qemu-user-static` 加 amd64 运行时库（`libc6:amd64` 等）。手机上就是这么做的，脚本里有注释说明。

### 签名

`build-apk.sh` 从环境变量读取 keystore，不要把密钥写进仓库：

```bash
export KS_PATH=/path/to/your.jks
export KS_PASS=...
export KEY_ALIAS=...
export KEY_PASS=...
```

首次创建：

```bash
keytool -genkeypair -v -keystore my.jks -alias mykey \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass <密码> -keypass <密码> \
  -dname "CN=YourName, OU=Dev, O=Dev, L=CN, S=CN, C=CN"
```

**备份这个 keystore**。丢了就无法覆盖安装新版，只能卸载重装（本地数据会清空）。

### 自动发布 APK

向 `main` 推送代码时，GitHub Actions 会自动构建
`build/calorie-tracker.apk`，并更新同一个 Release 下载地址：

```text
https://github.com/xinglight7/calorie-tracker/releases/download/latest-apk/calorie-tracker.apk
```

未配置 `KS_B64`、`KS_PASS`、`KEY_ALIAS`、`KEY_PASS` 四个 Secret 时，工作流会
使用自动生成的 CI 签名，生成的 APK 可以直接侧载安装。配置正式签名后，工作流会
自动改用正式密钥。

## 已知限制

- 数据存在 `localStorage`，清理浏览器/应用数据会丢失。设置页有导出备份。
- 卸载重装会清空所有数据。
- 未在 Google Play 或荣耀应用市场发布，侧载安装时系统会提示「身份未经核实 / 签名来源不明」——这是自签名应用的标准提示，不代表应用本身有问题。
- 食谱营养数据需自己填，默认值只是示例占位。
- 当前 WebView 尚未完整实现 Android 原生文件选择器和 Blob 导出桥接，备份导入/导出仍需继续完善。
- 当前 `allowBackup` 仍为开启状态，正式发布前应关闭，避免系统自动备份健康数据。

## 后续改进

- 用 Android Storage Access Framework 实现可靠的 JSON 备份导入、导出
- 对备份文件结构、数值范围和日期格式做完整校验
- 为清空和删除操作增加确认或撤销
- 关闭自动备份，并完善隐私说明
- 补充系统字体缩放与无障碍标签

## 许可

个人使用项目，未附许可协议。

## 在 arm64（aarch64）机器上构建

Google 只发布 x86_64 版的 `aapt2` 与 `zipalign`。若你的机器是 arm64（如树莓派、arm 服务器、部分手机环境），需要 `qemu-user-static` 加 amd64 运行时库：

```bash
apt-get install -y qemu-user-static
dpkg --add-architecture amd64
# 若源里没有 amd64（如 ports.ubuntu.com），需手动下载 amd64 的 deb 并解包：
#   libc6 / libstdc++6 / libgcc-s1 / zlib1g
```

然后把 x86_64 加载器放到系统预期路径，并把二进制包装成 qemu 调用：

```bash
# /lib64/ld-linux-x86-64.so.2 需存在（来自 amd64 的 libc6 包）
cat > $ANDROID_HOME/build-tools/34.0.0/aapt2 <<'WRAP'
#!/bin/bash
exec /usr/bin/qemu-x86_64-static /path/to/aapt2.real "$@"
WRAP
chmod +x $ANDROID_HOME/build-tools/34.0.0/aapt2
```

`zipalign` 还需要 build-tools 自带的 `lib64/` 目录里的 `libc++.so`，包装时加上：

```bash
export LD_LIBRARY_PATH=$ANDROID_HOME/build-tools/34.0.0/lib64:$LD_LIBRARY_PATH
```

`d8` 与 `apksigner` 是 Java 程序，与 CPU 架构无关，不需要处理。

本项目已在 arm64 + qemu 环境下完整验证通过（`versionCode 2`，产物与线上 APK 一致）。
