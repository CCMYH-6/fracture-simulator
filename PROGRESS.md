# PROGRESS

- [x] 查 Godot 最新稳定版：4.8-stable（2026-12-10 发布），官方 GitHub releases 下载 Linux 版到 ~/workspace/tools/，SHA512 校验 OK
- [x] 生成 1024px 程序化 PBR 纹理（沥青/混凝土/砖墙/建筑立面/玻璃店面/条纹遮阳棚/木箱/岩石/招牌，albedo+normal+roughness）
- [x] 游戏代码（GDScript）：6 场景、5 姿势、自定义高度、多刚体布娃娃、部位骨折累计、X 光骨架 HUD、速度表、重骨折慢动作特写、206 骨结算、送医修复过场
- [x] UI：游戏中只有骨架图/速度/暂停小按钮，设置只在主菜单；触屏拖动+捏合、键鼠拖动+滚轮、Esc 暂停、R 重开
- [x] headless 导入 + 脚本检查通过；xvfb 冒烟实测：城市陡坡最高速度 66 km/h、骨骼完整度降至 72%、骨折特写正常触发（build/smoke_mid.png）
- [x] export_presets.cfg：Windows Desktop + iOS（Bundle ID com.nancy.fracturesimulator，Team ID 占位）
- [x] GitHub Actions：build-ios.yml（macOS 无签名 IPA）、build-windows.yml
- [x] Windows exe 本机导出验证：官方模板 SHA512 校验 OK，导出 build/windows/骨折模拟器.exe（105 MB，PE32+ x86-64，PCK 嵌入）
- [ ] 推 GitHub 仓库出 IPA（等 Nancy 确认仓库方式，未推远程）
