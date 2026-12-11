# ABR Boost — 小米 10 低光自动亮度抬升模块

## 是什么

LSPosed 模块，hook `com.android.server.display.AutomaticBrightnessController#getAutomaticScreenBrightness`，
只在**亮度输出低于 0.12** 时做分段抬升，正常亮度段完全不动。

## 映射规则

```
v >= 0.12        -> 原样返回
v <  0.12        -> max(v, 0.0275)
v <= 0.0005      -> 原样返回（息屏/无效值）
```

FLOOR 0.0275 来自实测校准：2026-12-11 用户在全黑房间手动把亮度调到 8/255
（实际输出 0.0275），确认这是最舒适的暗环境亮度。

## 实测结果（2026-12-11，小米 10 / MIUI 14 / Android 13）

| 环境 | 原始自动亮度 | 模块后 | 环境光 |
|---|---|---|---|
| 全黑 | 0.00772（0.77%） | **0.0275（2.75%）** | 0 lux |
| 正常室内光 | 0.17765（17.8%） | **0.17765（不变）** | 155 lux |

日志确认：

```
[ABRB] hooked methods: 2
[ABRB] brightness 0.007723615 -> 0.0275
```

## 文件

| 文件 | 说明 |
|---|---|
| `ABRBoost.apk` | 已签名安装包（12.5 KB） |
| `src/com/quife/abrboost/Main.java` | 模块源码 |
| `AndroidManifest.xml` | 清单（xposed 元数据） |
| `assets/xposed_init` | 入口类声明 |
| `build.ps1` | 一键编译打包脚本 |
| `sdk/` | 下载的 build-tools + platform（可删） |

## 重新编译

```powershell
.\build.ps1
# 产物：ABRBoost.apk
```

## 安装 / 启用

```bash
adb push ABRBoost.apk /data/local/tmp/
adb shell su -c "pm install -r /data/local/tmp/ABRBoost.apk"
```

然后 LSPosed 管理器 → 模块 → ABR Boost → 启用 → 作用域勾选「系统框架」→ 重启手机。

## 调整参数

改 `Main.java` 顶部三个常量后重新编译：

```java
private static final float FLOOR   = 0.08f;  // 暗环境目标亮度
private static final float KNEE    = 0.12f;  // 生效上限，超过不动
private static final float HARD_CAP = 0.15f; // 硬上限
```

## 禁用 / 卸载

- 临时关闭：LSPosed 管理器里关掉「启用模块」，重启
- 彻底卸载：`adb shell su -c "pm uninstall com.quife.abrboost"`，重启

## 风险与恢复

- 只改返回值，不注入服务、不改系统文件，功耗无影响
- 若异常（亮度不恢复、开机卡住）：Magisk 核心模式（音量下 + 电源）→ 删除 `/data/adb/modules/zygisk_lsposed` 或禁用模块
- 系统 OTA 升级后建议重新测试；若 MIUI 改了类名，日志里会看不到 `[ABRB] hooked methods`，需要重新找 hook 点

## 已知小问题

`getAutomaticScreenBrightness` 在某些调用路径返回 `NaN`，模块会打印 `NaN -> NaN` 但不改变结果，无害。
