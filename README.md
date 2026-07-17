# Fishing Chef Ultimate

主脚本：

`C:\Users\ROG\Desktop\auti\FishingChefUltimate.lua`

## 功能

- 自动钓鱼：`CastRequest` → 等待 → `MinigameResolved`
- 钓鱼地点选择、钓鱼时固定位置、速度参数调整
- 自动出售：优先读取真实鱼类库存并分批出售
- 可选 ID Sweep 出售兼容模式
- 自动制作 `Nigiri`、`Sushi`、`Sashimi`
- 当前库存统计、单次钓鱼/出售/烹饪
- 已知钓鱼区域传送、保存和恢复位置
- WalkSpeed、JumpPower、Fly、Noclip、Infinite Jump、Anti Fling
- Fullbright、No Fog、昼夜锁定、FPS Boost
- Anti AFK、客户端 Anti Kick、断线重连
- Fish Service Remote 扫描、装备 Remote 扫描、Remote Spy
- JSON 配置保存、运行统计、完整卸载

## 使用

在支持 Luau executor API 的环境中执行
`FishingChefUltimate.lua` 全部内容。

菜单快捷键：`RightShift`

Fly 操作：

- `W/A/S/D`：移动
- `Space`：上升
- `LeftControl`：下降

## 验证顺序

1. 注入后确认状态显示 `Fishing remotes ready`。
2. 点击 `Run one fishing cycle`，确认可以完成一次钓鱼。
3. 点击 `Show inventory count`，确认 `RequestFishData` 返回库存。
4. 再分别启用自动出售和自动烹饪。
5. 若游戏更新导致 Remote 名称变化，在 `System` 页执行 Remote 扫描，并启用 Remote Spy 后手动操作一次。

## 已验证项目

- Lua 5.1 语法解析通过。
- 脚本不依赖外部 UI 库。
- 自动任务使用可取消 token，卸载时会停止并断开连接。

