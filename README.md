# Brawlhalla Mac Dual-Pad Fix

I wanted to play **Brawlhalla → Offline Play → Couch Party** with two
wired controllers on one Mac. My GameSir worked immediately. The Mac
could see the second controller on USB, but Brawlhalla couldn't use it
as a second gamepad.

This is the workaround for that specific setup. **Player Two** is the
menu bar app included here. It leaves the GameSir alone and lets the
second person play using Brawlhalla's keyboard controls.

| My controller | What macOS sees | How it joins |
| --- | --- | --- |
| GameSir | DualShock 4 | Use the game's native controller support |
| Second wired pad | Xbox One USB `045e:02dd`, interface 0 | Press X to join as the keyboard player |

Only the Xbox USB ID above is handled. The app sends keys only while
`BrawlhallaAir` is in front. It doesn't install a driver or create a
virtual controller. Other games and other Xbox models are outside scope.

## What worked here

We could select characters independently with the original workaround.
With Chrome and Ego Lite open, all five software USB reconnects on v1.1
restored Xbox input reports while the GameSir stayed connected. A browser
can still claim the interface first. If that happens, leave Player Two
running and reconnect the Xbox cable.

To check both players, join Couch Party with the GameSir, press X on
the Xbox, then move each character selector separately. Once the stage
loads, check movement for each player. A full match with the current
build is still unverified. The automated tests replay input locally.

## 我的双手柄问题

我想在一台 Mac 上和朋友用两只 USB 手柄玩 Brawlhalla 沙发派对。
盖世小鸡被识别成 DualShock 4，游戏可以直接用。另一只手柄以
Xbox One（`045e:02dd`）接入，Mac 能看到 USB 设备，游戏却用不了。
所以我让第二只手柄操作游戏里的键盘玩家，第一只保持原样。
这个修复目前只针对上面这套组合。我们曾分别选人成功，当前版本
还没有验证两人能打完一局。

Mac 菜单栏里的手柄图标负责连接 Xbox One USB 手柄。
实心表示已连接、已授权且没有暂停。只有 Brawlhalla 在前台时
才会发送键盘输入。退出游戏后仍能等待下次使用。

在「离线游玩 → 沙发派对」让盖世小鸡以 DualShock 4 身份加入，再用 Xbox 的 X
加入键盘玩家。默认 A 跳、X 轻击、B/Y 重击、肩键拾取、
扳机闪避，Menu 回车、View 返回。十字键与左摇杆共用方向。
左键点击菜单栏手柄打开面板，右键打开快捷菜单。按下手柄键时
对应名称会亮起。选择新键立即保存，选「关闭」可停用该键。
动作说明按游戏默认键位显示，自定义的按钮会隐藏说明。
绑定相同键时，最后一个按钮松开才会发出松键。键名按美式物理键位。

## 安装与管理

需要 macOS 27 和 Xcode 27，详见 [requirements.json](requirements.json)。
默认使用临时签名，重新构建后可能需要重新授权。若有稳定的本地
签名证书，可先设置环境变量 `SIGN_IDENTITY`。

```sh
./test
./build
./install
```

安装会替换已有的同标识 Player Two，并启动登录代理。应用安装到
~/Applications/Player Two.app，登录时由用户 LaunchAgent 启动。
macOS 27.4 在「隐私与安全性 → System & App Protection Override」
添加已安装的 Player Two；此系统权限允许控制其他应用。
菜单退出后本次会话停止，可重新打开应用或下次登录恢复。
永久停止自启可卸载对应 LaunchAgent 并移走该 plist，保留偏好。

- `player-two status` 查看连接、前台状态、授权与映射。
- `player-two keys` 查看可用名称，区分大小写。
- `player-two set A Space` 改 A 键，`player-two set A Up` 恢复。
- `player-two pause` 和 `player-two resume` 暂停或恢复映射。
- `player-two reset` 恢复全部默认键位。无效参数返回 2。

配置可在菜单退出时修改。工具只读取指定 USB 型号，不读取键盘，
不向浏览器发送按键，不修改浏览器配置。若其他应用已独占接口，
保持 Player Two 运行并重插 Xbox。工具不会强制终止其他进程。

## USB 重连

1.1 在设备尚未配置时选择它的 USB 配置。对本工具已打开的
045e:02dd，如果两秒后还没有第一帧有效手柄数据，会让系统重新识别
该设备，连续最多两次。期间 Xbox 会短暂断开，浏览器无需退出。
收到有效数据后即使一直没有按键也不会触发此恢复。
`usb: ready` 表示收到手柄报告，`inputSeen` 表示本进程观察到按键
或方向活动。两者均不代表游戏已加入第二位玩家。

## License

GPL-3.0-only. This unofficial project includes no game files.
