# 骨折模拟器（Fracture Simulator）

Godot 4.8 原生版，双平台：**iPhone + Windows**，同一工程、GDScript。
玩法：红衣黄帽人物从自定义高度坠落，在陡坡城市街道等场景里布娃娃翻滚，
左上角 X 光骨架图实时显示骨折程度，重骨折触发慢动作 X 光特写，
结束按 206 块骨头结算（shattered / broken / cracked），可送医修复。

## 工程结构

```
project.godot          工程配置（Mobile 渲染器、Jolt 物理 90Hz、MSAA）
main.tscn              主场景（逻辑全在脚本里程序化构建）
scripts/main.gd        游戏主逻辑：场景生成、布娃娃、骨折系统、UI、流程
scripts/skeleton_hud.gd X 光骨架图绘制
assets/textures/       高清程序化 PBR 纹理（1024px，albedo/normal/roughness）
tools/gen_textures.py  纹理生成脚本（PIL，可重新生成）
tools/smoke_test.gd    冒烟测试：自动开局、模拟、截图、报告
export_presets.cfg     Windows + iOS 导出预设
.github/workflows/     build-ios.yml（macOS 出 IPA）/ build-windows.yml
build/                 导出产物与冒烟截图
```

场景：城市陡坡、混凝土楼梯、采石场、木箱堆场、安全气垫、屋顶坠落。
姿势：站立、跳水式、大字型、抱膝、超人式。高度 2–60 m 可调。

操作：拖动旋转视角，双指捏合 / 滚轮缩放，Esc 或右上角按钮暂停，R 重开。
游戏中画面只有左上角骨架图、右下角速度、右上角小暂停按钮；
场景/高度/姿势选择只在主菜单出现，不挡视野。

## Windows 版

本机（Linux）已用官方导出模板直接导出，产物在 `build/windows/骨折模拟器.exe`
（单文件，PCK 已嵌入）。拷到 Windows 电脑双击即可玩，无需安装。
首次运行 SmartScreen 可能提示「未知发布者」，点「更多信息 → 仍要运行」。

自己重新打包：装 Godot 4.8 + 导出模板后，在工程目录执行

```bash
godot --headless --path . --export-release "Windows Desktop" "build/windows/骨折模拟器.exe"
```

或把工程推到 GitHub 后手动触发 `Build Windows` workflow 下载 artifact。

## iOS 版（出 IPA + 签名安装）

本机是 Linux，没有 Xcode，iOS 包只能在 macOS 上编译。已配好
`.github/workflows/build-ios.yml`：在 macOS runner 上下载 Godot 4.8、
导出 Xcode 工程、`xcodebuild` 无签名构建、打包**未签名 IPA** 并上传 artifact。

步骤：

1. 把本工程推到你自己的 GitHub 仓库（等你确认仓库方式后再推，现在没推）。
2. 仓库 Actions 页手动运行 **Build iOS (unsigned IPA)**，等它跑完。
3. 下载 artifact `FractureSimulator-unsigned-ipa`，得到 `FractureSimulator-unsigned.ipa`。
4. 用免费 Apple ID 签名安装（三选一）：
   - **Sideloadly**（Windows/Mac）：手机连电脑，拖入 IPA，填 Apple ID 安装。
   - **AltStore**：电脑装 AltServer，手机装 AltStore 后从文件导入 IPA。
   - **SideStore**：电脑设置一次，之后手机上无线续签。
5. iPhone 上：设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书。

注意：

- 免费 Apple ID 签名 **7 天过期**，过期后重签/续签即可，存档不丢。
- Bundle ID 是 `com.nancy.fracturesimulator`；`export_presets.cfg` 里
  `application/app_store_team_id="YOUR_TEAM_ID"` 是占位，无签名构建不需要改；
  若以后用付费开发者账号正式签名，把它换成你的 Team ID。
- 最低 iOS 15.0。Apple ID 密码只填在签名工具里，不要发给任何人（包括我）。

## 已知限制

- 纹理是代码生成的高清程序化材质，不是主机游戏的扫描级素材；
  画质已按移动端可承受拉满（PBR + 法线/粗糙度、动态阴影、雾效、MSAA、速度 FOV）。
- 布娃娃是多刚体 + 铰链关节，骨折按部位冲击能量累计，不是医学模拟。
- iOS 构建未在本机验证（无 Xcode），workflow 按 Godot 官方 iOS 导出流程写，
  首次在 GitHub 上跑可能需要按报错微调 scheme 名或模板路径。
- 声音暂未加入。

## 重新生成纹理

```bash
python3 tools/gen_textures.py   # 需要 Pillow
```

> iOS 打包：GitHub Actions macOS runner 生成未签名 IPA，免费 Apple ID 签名安装（7 天续签）。

<!-- ci trigger 2026-12-27 -->

<!-- ci retry 2 -->

<!-- ci retry evening -->

<!-- ci retry 2026-12-28 18:50 -->

<!-- ci retry 3 -->

<!-- ci retry 2026-12-29 morning -->

<!-- ci retry 2026-12-29 afternoon -->
