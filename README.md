# 方块远征

一款为 Android 设计的竖屏方块闯关游戏。以清晰易读的棋盘、霓虹科幻视觉、逐步加快的节奏和 30 个分数目标关卡为核心。

## 打开项目

使用 Godot 4.8 Stable 打开本目录中的 `project.godot`，运行 `scenes/main.tscn`。项目使用 GDScript，不需要额外插件或资源包。

## 已包含

- 30 关闯关流程、目标分数和三星评价
- 七种经典方块、七袋随机、暂存和后三块预览
- 手势和屏幕按钮操作、软降、硬降和落点影子
- 进度本地保存、切后台自动暂停
- 霓虹面板、渐变高光方块、消行粒子和动态背景
- 教程、设置面板、减少动态效果选项
- 每 3 个已完成关卡后展示一次插屏广告，可一次性购买去广告

目标分数从 5,000 开始，每关增加 15,000。消除 1 至 4 行分别得 100、300、500、800 分，并乘当前关卡等级。通关得一星，累计消除 5 行得两星，10 行得三星。分数目标可在试玩后继续调整。

## 广告与去广告购买

Android 开发包使用 Google 官方测试广告位，不会产生广告收入。正式发布前，需要在 AdMob 创建应用和插屏广告位，并在 `scenes/main.tscn` 的 `Admob` 节点填入真实 Android 应用 ID、插屏广告位 ID，然后将 `is_real` 改为 `true`。

一次性去广告商品 ID 为 `block_expedition_remove_ads`。请在 Google Play Console 创建并启用同 ID 的一次性应用内商品并设置价格。Google Play 购买需通过 Play 测试轨道验证；侧载 APK 只用于试玩和广告测试。详见 [Google Play Billing 配置说明](https://godot-sdk-integrations.github.io/godot-google-play-billing/google_play_console_setup.html)。

## Android 导出

项目包含 Android 导出预设 `Android`，包名为 `com.jim8523.blockexpedition`。使用 Godot 4.8 Stable 和匹配版本的导出模板，并在编辑器设置中配置 Android SDK 与 JDK 17，即可生成 APK。预设导出路径为 `build/block-expedition-debug.apk`。本地调试包使用调试签名；发布商店版本前需配置自己的发布密钥。

## 许可证

项目采用 MIT 许可证，详见 [LICENSE](LICENSE)。捆绑插件许可见 [third_party_licenses](third_party_licenses/)。
