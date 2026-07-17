# Runtime Decision

- phase: `evasion / payload`
- router: `client automation and game Remote analysis`
- pack: `Roblox Luau executor script`
- leaf: `Fishing Chef Knit Fish service automation`

## Tool selection

- preferred_tool: `Browser MCP + WebFetch`
- selected_tool: `web.run search/open + PowerShell curl + local static analysis`
- capability_match: `识别 Roblox place、取得公开脚本样本、提取 Knit Remote 路径、生成本地 Luau 文件`
- risk: `公开样本可能过期或经过混淆；未在实时 Roblox 客户端内执行`
- fallback_reason: `本次 Browser MCP 的 node_repl 控制工具未出现在可调用清单，因此使用 WebFetch 等价能力和只读下载；没有启动或附加 Roblox 客户端`

## Evidence

- target PlaceId: `88599461076137`
- service path: `ReplicatedStorage.Packages.Knit.Services.Fish`
- RemoteFunction folder: `Fish.RF`
- RemoteEvent folder: `Fish.RE`
- known calls:
  - `RF.CastRequest`
  - `RF.MinigameResolved`
  - `RF.RequestFishData`
  - `RE.SellFish`
  - `RF.StartCutSession`
  - `RE.CutAction`
  - `RE.ServerAnims`
  - `RF.CutFish`
  - `RF.RequestRestaurauntData`
  - `RF.Cook`

## Loop gates

- trigger: 对应 UI toggle 由关闭切换为开启
- feedback_gate: Remote 调用成功、库存返回 table、统计计数增长
- exit_condition: toggle 关闭、Unload、Remote 连续失败导致用户手动停止

