# UE 客户端开发面试题库 · 02 网络同步 / GAS / 动画 / AI

> 标记：**★★★ 高频必答** / **★★ 常问** / **★ 加分深挖**
> 网络题回答结构建议：**先说机制 → 再说 UE 里的接口/流程 → 最后说项目场景与踩坑**。

---

## 一、网络模型与角色权限

### 1. ★★★ UE 的网络架构是什么？DS 与 Listen Server 的区别
- **Client-Server 权威模型**：服务器有权威（Authority），负责状态裁决；客户端发输入、做预测与表现。
- **Dedicated Server（DS）**：独立服务器进程，无本地玩家（`-server -nullrhi`），安全性最高、成本最高，竞技游戏常用。
- **Listen Server**：某个玩家同时是服务器（其 `APlayerController` 在本地），开发/休闲联机常用；优点是零服务器成本，缺点是作弊者即房主 + 房主网络差拖累所有人。
- 追问：PIE 的 `Play As Listen Server / Client` 差异，`NetMode` 枚举（`NM_Standalone`、`NM_DedicatedServer`、`NM_ListenServer`、`NM_Client`）。

### 2. ★★★ Authority、Role、RemoteRole
- `HasAuthority()`：本端是否有权（`NM_Standalone` 与服务器端为 true）。
- `Role` / `RemoteRole`：`ROLE_Authority` / `ROLE_AutonomousProxy`（自己控制的 Pawn）/ `ROLE_SimulatedProxy`（别人控制的 Pawn）/ `ROLE_None`。
- 关键区分：**`HasAuthority()` ≠ `IsLocallyControlled()`**。前者判断「谁说了算」，后者判断「本机是不是这个 Pawn 的操控者」。拥有者在服务器上两者都为真；客户端上有 `IsLocallyControlled` 为真而 `HasAuthority` 为假。
- 常见错误：在客户端用 `HasAuthority()` 做表现分支，导致 list/non-DS 表现不一致。

### 3. ★★★ 一个 Actor 要被复制到客户端需要哪些条件
- `bReplicates = true`（构造函数里设，或用 `SetReplicates`）。
- Actor 在服务器上 spawn（或关卡里放置，DS 都算服务器）。
- Owner 匹配（`SetOwner`，且客户端能解析到 Owner）。
- 通过**相关性（Relevancy）**检查：在 `NetCullDistanceSquared` 内、未 `Dormant`、通过 `IsNetRelevantFor`。
- 客户端有对应 `UClass`（`-client` 打包时类被 Cook 掉会变成不可见/占位）。
- 追问：`bAlwaysRelevant`、`bOnlyRelevantToOwner`、`NetPriority`、`NetUpdateFrequency`。

### 4. ★★★ `bReplicates` 与 `bReplicateMovement` 的区别
- `bReplicates=true`：属性/RPC 参与复制（Actor 本身被同步到客户端）。
- `bReplicateMovement=true`：把 `ReplicatedMovement`（位置/速度/旋转）也同步，并驱动客户端插值/预测。位置同步在 UE 里是 `APawn`/`ACharacter` 的 `CharacterMovementComponent` 通过 `bReplicateMovement` + `ReplicatedMovement` 结构来完成。
- 纯视觉 Actor（特效、场景道具）可只复制少量属性、关掉移动复制以省带宽。

### 5. ★★★ 属性复制怎么做？完整流程
- C++：成员加 `UPROPERTY(Replicated)` 或 `UPROPERTY(ReplicatedUsing=OnRep_X)`。
- 覆写 `void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const`，里面 `DOREPLIFETIME(A, Health);` 或 `DOREPLIFETIME_CONDITION(A, Ammo, COND_OwnerOnly);`。
- 服务器改值 → 复制系统在 `NetUpdateFrequency` 节拍下比对 dirty → 序列化 → 客户端反序列化 → 触发 `OnRep_X`（**仅客户端且值变化时**）。
- 蓝图：变量勾 `Replication` 下拉（`Replicated` / `RepNotify`）。
- 坑：`OnRep` 在服务器上**不会**为本地修改自动调用（要手动调或用 `MARK_PROPERTY_DIRTY_FROM_NAME`）。

### 6. ★★★ `Replicated` 与 `ReplicatedUsing` 的区别，OnRep 何时调用
- `Replicated`：只同步值，无回调。
- `ReplicatedUsing=OnRep_X`：值变化后客户端回调 `UFUNCTION() void OnRep_X();`（可用旧值做比较/补间）。OnRep **不在服务器调用**；只在该属性首次同步与后续变化时调用。
- 常见用途：更新 UI、播放受击表现、补间位置、触发音效。

### 7. ★★★ 条件复制有哪些？`COND_OwnerOnly` / `COND_SkipOwner` / `COND_SimulatedOnly`
- `COND_None`（默认）、`COND_InitialOnly`（只初始）、`COND_OwnerOnly`（只给拥有者，如背包/技能CD）、`COND_SkipOwner`（跳过拥有者，拥有者本地已预测）、`COND_SimulatedOnly`（只给模拟端，用于校正别人看到的自己）、`COND_AutonomousOnly`、`COND_Custom`。
- 意义：省带宽 + 避免重复表现（拥有者已本地预测的东西不要再同步给他）。

### 8. ★★ RPC 三种类型与执行端
| 类型 | 声明 | 执行端 |
|---|---|---|
| Server RPC | `UFUNCTION(Server, Reliable)` | 客户端调用 → 服务器执行 |
| Client RPC | `UFUNCTION(Client, Reliable)` | 服务器调用 → 目标客户端执行 |
| NetMulticast | `UFUNCTION(NetMulticast, Unreliable)` | 服务器调用 → **所有**相关客户端（客户端调用会被拒绝） |

- 前提：**执行 Server RPC 必须在拥有权链路上**（调用者的 `Owner`/`GetOwner()` 能追溯到拥有它的连接；典型是 `PlayerController` 拥有 `Pawn`）。客户端在非拥有 Actor 上调 Server RPC 会失败（日志警告 "RPC called on Actor that is not owned by the connection"）。
- 校验：`_Validate` 函数（如 `ServerFire_Validate`），返回 false 会踢人/记录；参数需是复制友好的（不能用引用/模板/指针）。

### 9. ★★ Reliable 与 Unreliable 怎么选
- Reliable：有 ACK + 重传，保证送达但可能累积延迟（队头阻塞）。
- Unreliable：可能丢，适合高频、可丢的表现（位置更新、特效、非关键音效）。
- 选择：开火/换弹/拾取等状态变更 → Reliable；每帧移动/瞄准方向 → Unreliable + 自己补插值；NetMulticast 的爆炸特效 → Unreliable。

### 10. ★★★ 属性复制是「可靠」的吗？会每帧收到吗
- 属性复制不是每帧强制同步：受 `NetUpdateFrequency`（默认 ~100Hz 上限/实际按带宽节流）、`NetPriority`、带宽预算、相关性影响；多次快速变化只会同步**最终值**（中间值可能丢）。
- 属性复制本身是「尽力送达」的可靠通道（最终值保证），但**不保证每一次中间变化**。
- 追问：想保证每次变化（如连击计数）要用 RPC 或 FastArray/自定义事件复制。

### 11. ★★ 移动同步是怎么做的？`CharacterMovement` 为什么要单独处理
- `UCharacterMovementComponent` 自带客户端预测 + 服务器权威：
  - 客户端本地立即模拟（`AutonomousProxy`），把移动包（`FSavedMove_Character`）发服务器；
  - 服务器执行 `ServerMove` 校验（速度上限/穿墙），发现不符就 `ClientAdjustPosition` 回滚校正；
  - 其他玩家（`SimulatedProxy`）通过 `ReplicatedMovement` 插值（`NetUpdateFrequency` + 插值延迟）。
- 关键参数：`MaxWalkSpeed`、`MaxAcceleration`、`NetworkSmoothingMode`（`Interpolation`/`Exponential`）、`ClientNetSendMoveDeltaTime`、`NetworkSimulatedSmoothLocationTime`。
- 追问：**为什么自己控制的角色流畅、别人控制的会插值？** 前者走本地预测（无网络延迟），后者只有服务器状态，需要插值平滑。

### 12. ★★ 客户端预测是什么？为什么需要
- 客户端不等服务器回包就先执行输入效果（移动、开火表现），避免「输入延迟感」。
- 代价：可能预测错误 → 需要服务器校正/回滚（`ClientAdjustPosition`、GAS 的预测键回滚）。
- 预测只适用于**确定性/可重放**的逻辑；涉及随机数、物理、其他玩家状态的结果不能纯客户端预测。

### 13. ★★ 如何防止客户端作弊
- 一切裁决在服务器：伤害、命中、拾取、扣血、位移合法性。
- 客户端只发**输入意图**（`Server` RPC 传输入），服务器校验范围/冷却/状态（`_Validate` + 逻辑校验）。
- 命中判定：服务器做（或客户端做「宽松命中」+ 服务器复核射线/距离/视线）。
- 校验移动：速度、`ServerMove` 的时间戳、`CharacterMovement` 内置的 `MaxSpeed`/`MaxStepHeight` 限制；反瞬移检测。
- 数据校验：配置表服务器下发、关键数值不信任客户端；`ServerCheat` 日志/录像审计。

### 14. ★★★ 带宽怎么降？大量怪物同步怎么优化
- 降频：`NetUpdateFrequency`（默认 100→可降到 20-30）、`MinNetUpdateFrequency`、`NetPriority`。
- 少复制：`bReplicates=false`（纯本地表现）、`COND_*` 条件复制、`Dormancy`（`DORM_DormantAll`/`DORM_DormantPartial`）、`NetCullDistanceSquared`。
- 数据结构：`FFastArraySerializer`（增量同步数组）、`PushModel`（`MARK_PROPERTY_DIRTY`，避免每帧全量比对）、自定义 `NetSerialize`（位压缩）。
- 合并表现：用少量「快照」Actor 同步大量怪物（如自研 snapshot + 客户端插值）、用 Multicast 事件批量下发。
- 监控：`stat net`、`net.TrackNetStats`、`-netprofile`、`Network Profiler` / Insights 的 Net 轨道。

### 15. ★★ `Dormancy` / `Relevancy` / `NetCullDistance` 的区别
- Dormancy：该 Actor 不活跃时停止复制（进入休眠），`FlushNetDormancy()` 唤醒。适合场景道具、远处 NPC。
- Relevancy：服务器判定「这个客户端需不需要该 Actor」，`IsNetRelevantFor`/`bOnlyRelevantToOwner`/`bAlwaysRelevant`。
- `NetCullDistanceSquared`：超出距离就不复制（也是客户端裁剪距离）。
- `NetPriority`：带宽竞争时的优先级，`Important` 的（玩家本体）高。

### 16. ★ FastArraySerializer 适合什么场景
- 大量「增删改」的数组（背包、Buff 列表、地面物品）：只同步变化项（增/删/改），而不是整个数组。
- 用法：`TArray<FMyItem> Items;` 元素继承 `FFastArraySerializerItem`，容器继承 `FFastArraySerializer`，实现 `NetDeltaSerialize`，在 `Replicated` 属性上用 `FFastArraySerializer`。
- 坑：必须保证 key 稳定（`ReplicationID`）、`PreReplicatedRemove`/`PostReplicatedAdd` 里处理客户端本地表现。

### 17. ★★ RPC 与属性复制怎么选
| 场景 | 选择 |
|---|---|
| 持续状态（血量、分数、背包） | 属性复制（+ OnRep） |
| 一次性事件（开火、拾取、播放特效） | RPC（Reliable 状态 / Unreliable 表现） |
| 高频连续量（位置、瞄准） | 移动复制 / Unreliable RPC |
| 数组增删 | FastArray |

- 经验：**状态用复制，事件用 RPC**；不要用 RPC 传状态（丢包后状态不一致），也不要用复制传一次性事件（不可靠中间态、OnRep 时序难控）。

### 18. ★★ DS 上常见的「客户端拿不到」问题排查
- `GameMode` 客户端不存在（设计如此）。
- Actor 没有 `bReplicates`、没有 Owner、超出 `NetCullDistance`、`Dormant` 了。
- 类没被 Cook（`-client` 打包缺类）。
- 调用 Server RPC 失败：不在拥有权链路 / `bOnlyRelevantToOwner` 导致 Actor 在客户端不存在。
- OnRep 不触发：属性没 `DOREPLIFETIME`、值没变化、在服务器端改（服务器不调 OnRep）。
- Multicast 只在服务器执行：客户端调用 Multicast 直接被忽略。

---

## 二、GAS（Gameplay Ability System）

### 19. ★★★ GAS 的核心类与职责
- `UAbilitySystemComponent`（ASC）：能力/属性/GE 的容器与执行入口，挂在 `PlayerState`（推荐，跨复活保持）或 `Pawn` 上。
- `UGameplayAbility`（GA）：一个技能，生命周期（`CanActivate` → `ActivateAbility` → `CommitAbility` → `EndAbility`），支持 `InstancedPerActor`/`InstancedPerExecution`/`NonInstanced`。
- `UGameplayEffect`（GE）：修改属性的「数据驱动」效果（Instant / Duration / Infinite），含 `Modifier`、`Execution`、`GrantedTags`、`Stacking`。
- `UAttributeSet`：属性集合（`FGameplayAttributeData`），`PreAttributeChange`/`PostGameplayEffectExecute` 做 clamp 与派生计算。
- `UGameplayCue`：表现层（特效/音效）与逻辑解耦，网络友好（服务器发 cue，客户端播）。

### 20. ★★★ 一个技能从输入到结束的完整流程
1. 输入（Enhanced Input / `AbilityInputID`）→ `ASC->AbilityLocalInputPressed(ID)` / `TryActivateAbilityByTag`
2. ASC 检查 `CanActivateAbility`：`Cost`、`Cooldown`、`BlockedTags`、`RequiredTags`、`ActivationOwnedTags`
3. `ActivateAbility` 开始（`InstancedPerActor` 实例复用）
4. `CommitAbility`：扣 Cost（GE Instant）、加 Cooldown（GE Duration）、检查是否还能继续
5. 播放 Montage（`PlayMontageAndWait`）、`WaitGameplayEvent`、`WaitDelay` 等 `AbilityTask`
6. 命中判定（服务器 `ApplyGameplayEffectToTarget` 造成伤害）
7. `EndAbility`：停 Montage、清 Task、移除 `ActivationOwnedTags`、结束 `CurrentAbility`
- 清理要做的：移除该技能的 tag、取消 `AbilityTask`、停止动画、清理预测键、重置状态机/输入锁。

### 21. ★★★ GAS 的网络策略（Replication Mode）
- `Full`：GE 复制到所有客户端（表现准确、开销最大，单机/合作可用）。
- `Mixed`（推荐）：GE 复制到拥有者（自己看到的 UI/预测正确），其他玩家只收到 `GameplayCue` 与属性变化的最小信息。
- `Minimal`：只复制最少信息（属性值 + cue），最省带宽，适合 MMO/大量单位。
- 追问：`Mixed` 下如何保证别人看到我的 Buff？→ 靠 `MinimalReplicationTags` + `GameplayCue`。

### 22. ★★ GAS 的客户端预测怎么工作
- GA 可设置 `NetExecutionPolicy`（`LocalPredicted` / `LocalOnly` / `ServerInitiated` / `ServerOnly`）。
- `LocalPredicted`：客户端先执行（预测），服务器再执行；不一致时服务器发 `ClientActivateAbilityFailed/` 回滚，客户端用 **预测键（PredictionKey）** 追踪可回滚的 GE 应用。
- 属性预测：`UAttributeSet` 的预测属性有 `_Fast` 版本数组，回滚时恢复；因此**自定义预测逻辑要谨慎**（不能预测随机数、服务器才能决定的结果）。

### 23. ★★ GE 的叠加（Stacking）与持续时间刷新
- `StackingType`：`AggregateBySource`（每个来源各自叠）/ `AggregateByTarget`（目标上合并）。
- `StackLimitCount`、`StackDurationRefreshPolicy`（`RefreshOnSuccessfulApplication`）、`StackExpirationPolicy`（`ClearEntireStack`/`RemoveSingleStackAndRefreshDuration`）。
- 用途：DOT 层数、Buff 层数、连击加成。

### 24. ★★ 如何用 GAS 设计伤害流程（防作弊）
- 伤害计算在服务器：`GameplayEffectExecutionCalculation`（`Execute_Implementation` 里读 `FGameplayEffectCustomExecutionParameters` 计算）。
- 客户端只负责表现（`GameplayCue`）与预测（可选）。
- 结构：`Damage = f(BaseAttack, Defense, Crit, ...)`，在 `ExecutionCalculation` 里读 `FGameplayEffectAttributeCaptureDefinition`（Source/Target 的 `Snapshot`/`Instant`）。
- 追问：`Snapshot`（快照，施法瞬间取值）与 `Instant`（结算时取值）对「技能途中属性变化」的影响。

### 25. ★ GameplayCue 与 GameplayTag 的关系
- Cue 由 Tag 驱动（`GameplayCue.Skill.Fire`），服务器/客户端都可以触发 `ExecuteGameplayCue`。
- 表现层解耦：GA/GE 只发 cue tag，具体特效由 cue 处理（`UGameplayCueNotify_Actor` / `_Static` / `_Burst`）。
- 好处：换特效不改技能逻辑、可本地表现、网络开销小（只传 tag）。

### 26. ★ 为什么 ASC 建议挂在 PlayerState 上
- 跨 Pawn 重生保持（属性/冷却/技能状态不丢）；服务器与客户端都有 PlayerState（复制到所有人）。
- 挂 Pawn 的问题：死亡/换角色丢状态、复制到所有客户端（属性可能不该给别人看，需 `COND_OwnerOnly`）。
- 移动端/AI 可以挂 Pawn（AI 没有 PlayerState 复制需求）。

---

## 三、动画

### 27. ★★★ 动画蓝图与 Montage 的区别与场景
- **AnimBP**：状态机 + 混合节点 + 逻辑（`AnimGraph`、`EventGraph`），适合**持续状态过渡**（Idle↔Run↔Jump）、移动混合、上下半身分离。
- **Montage**：单次/可中断的动画序列组合（`Slot` + `Segment`），适合**一次性动作**（攻击、换弹、受击、交互），可与 GAS 配合，支持 `AnimNotify` 触发逻辑。
- 选择：近战攻击 → Montage；跑走切换 → 状态机。
- 坑：Montage 必须在 AnimBP 里有对应 `Slot` 节点才会播放；`Montage` 的 `BlendIn/BlendOut` 与 `Slot` 的 `DefaultSlot` 配置要匹配。

### 28. ★★★ 边跑边换弹（上下半身分离）怎么做
- `Layered Blend per Bone`：上半身用换弹 Montage/上层状态机，下半身保留跑动；`Bone` 名（`spine_01`）与 `Blend Depth` 控制分割。
- 或者 `Anim Layer`/`Slot` + `Blend Weight`。
- 追问：`Aim Offset`/`Additive` 做瞄准偏移；`Sync Group` 让左右脚相位对齐。

### 29. ★★ 动画事件怎么触发？AnimNotify vs NotifyState
- `AnimNotify`：某一帧触发一次（播放特效、音效、结算伤害）。
- `AnimNotifyState`：区间通知（`NotifyBegin`/`NotifyTick`/`NotifyEnd`），用于武器拖尾、无敌帧、碰撞开关。
- GAS 里可用 `WaitGameplayEvent` 监听 `AnimNotify` 发的 `GameplayEvent`（`SendGameplayEventToActor`）。
- 坑：Notify 在专用服务器上也触发（取决于 `bTriggerOnDedicatedServer`），伤害结算要防重复。

### 30. ★★ Root Motion 与网络同步
- Root Motion 让动画驱动位移（`Root Motion Mode`：`Ignore`/`Force Root Lock`/`Root Motion from Everything`）。
- 网络：`bRootMotionEnabled` + `RootMotionSource`（`FRootMotionSource`）在服务器权威下执行，客户端预测后再校正；`CharacterMovement` 内置 `ApplyRootMotionSource`。
- 坑：Root Motion 与预测冲突会出现「抖动/回拉」；`RootMotion` 曲线与 `bUseControllerRotationYaw` 的相互作用。

### 31. ★★ Montage 播完如何收到事件
- `UAnimInstance::Montage_OnBlendOut`/`OnMontageEnded`（绑定 `Montage_SetEndDelegate`）。
- GAS：`UAbilityTask_PlayMontageAndWait` 提供 `OnCompleted`/`OnBlendOut`/`OnInterrupted`/`OnCancelled`（推荐）。
- 蓝图：`Play Montage` 节点的 `On Completed` 输出引脚。

### 32. ★ 骨骼 Socket / 挂点怎么用
- 骨骼上加 `Socket`，代码 `Mesh->GetSocketLocation(FName("hand_r"))`、`GetSocketTransform`；武器挂 `AttachToComponent(Mesh, ..., SocketName)`。
- 追问：运行时改挂点、多武器切换、`AttachSocketName` 同步问题（客户端/服务器都要一致）。

### 33. ★ 动画性能怎么优化
- 减少 `AnimBP` 更新开销：`Update Rate Optimizations`（`URO`，远处降帧）、`Fast Path`（保证不相干节点避免）、关闭不必要 `Pose Snapshot`。
- 并行动画评估（`Parallel Anim Evaluation`）；`bEnableUpdateRateOptimizations`、`AnimUpdateRate`。
- 骨骼数/蒙皮：LOD（`Skeletal Mesh LOD`）、减少骨骼、`Update Rate`、`Bone Weighted`。
- `Motion Matching`（UE5.4 有 `Pose Search`）开销大，需按场景降频。

### 34. ★ 同步组与插值
- `Sync Group`（`SyncGroupName`）+ `Sync Marker` 让不同动画相位对齐（走/跑切换不跳脚）。
- 客户端动画的插值：`CharacterMovement` 的 `NetworkSmoothing` 让动画与位置一致；`Root Motion` 模式影响插值方式。

---

## 四、AI

### 35. ★★ 行为树四种节点
- `Composite`：`Selector`（任一成功即成功）、`Sequence`（全部成功才成功）、`Simple Parallel`。
- `Task`：叶子，执行动作（移动到、等待、播放动画）。
- `Decorator`：条件/修饰（`Blackboard` 条件、`Cooldown`、`Loop`），决定分支是否执行。
- `Service`：按频率在分支上执行后台逻辑（更新黑板、跑 EQS 查附近玩家）。

### 36. ★★ 「敌人寻路到玩家跟前攻击」怎么搭
- `Service`（挂在 `Selector`/`Sequence` 上，0.5s 一次）：`Run EQS` 或 `GetRandomReachablePoint` + 设置黑板 `TargetActor`。
- `Decorator`：`Blackboard` 判断 `TargetActor` 是否有效、距离是否在攻击范围。
- `Task`：`Move To`（`TargetActor`）→ 成功后再 `Custom Task` 播攻击 Montage / 触发 GAS 技能。
- 追问：黑板值共享（`Blackboard` 是每个 BT 实例独立，但 `Blackboard Component` 可被多个系统读写）、BT 与 `AIController` 的关系（`UBehaviorTreeComponent` 挂在 AIController 上）。

### 37. ★ 大量 AI 的性能优化
- 降低 BT 更新频率、简化远处 AI（关闭 BT/感知，只做移动）、`AI Perception` 降频、EQS 降频/缓存结果。
- 用 `NavMesh` 的 `NavMeshBoundsVolume` 控制生成范围，`Navigation Invoker` 做动态寻路。
- 对象池 NPC、`Mass Entity`（UE5 的 ECS 方案）处理海量单位。

### 38. ★ AI 感知系统
- `UAIPerceptionComponent` + `UAISenseConfig_Sight/Hearing/Damage/Team/Prediction`。
- 视觉：视野角度、距离、`PeripheralVisionAngleDegrees`、`Affiliation`；听觉：`MakeNoise`/`UAISense_Hearing`。
- 事件：`OnTargetPerceptionUpdated`（感知到/丢失）。

---

## 自测清单
- [ ] 一个 Actor 复制的前提条件（5 条）
- [ ] `HasAuthority` 与 `IsLocallyControlled` 的区别
- [ ] 客户端预测 + 服务器校正的移动同步流程
- [ ] 三种 RPC 的执行端与所有权限制
- [ ] 条件复制与 FastArray 的适用场景
- [ ] GAS 一个技能的完整生命周期与清理项
- [ ] GAS 三种网络策略的区别
- [ ] Montage 与 AnimBP 状态机的分工，LayeredBlend 原理
