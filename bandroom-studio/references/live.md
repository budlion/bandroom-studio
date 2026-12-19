# 实时控制

Mac 应用中点“工程 → 进阶工具 → 开启本机 Agent 控制”。默认关闭，退出后失效。只开放给本机同一用户进程，不接受网络请求、文件路径或脚本执行命令，不传输原始人声。消息上限 2 MiB。用户未开启时可先离线渲染。

```sh
"$BR" live '{"action":"status"}'
"$BR" live '{"action":"project"}'
"$BR" live '{"action":"track","track":1}'
"$BR" live '{"action":"loop","first":1,"last":4,"enabled":true}'
"$BR" live '{"action":"play","bar":1}'
"$BR" live '{"action":"stop"}'
```

- seek 接受 bar，mode 接受 0 演奏、1 编辑、2 扒曲。metro、full、fold、board 使用布尔 enabled。
- hit 使用 track、note 和 velocity，record 使用 enabled、track、bar，只支持乐器。禁止通过接口打开麦克风。
- `"$BR" apply 变化.js --play` 先读取当前作品，离线应用脚本，再将结果写入应用并试听。确认没有同时编辑或正在录制。取消 --play 可只修改。
- `"$BR" push 工程.json` 替换当前工程。undo 撤回一次改动。save 会覆盖该风格的本机会话。project 不返回录音，不能用作含人声工程的完整备份。
- 如 status 里的 silent 为 true，不能声称已实际外放。改用离线 WAV 供试听。

### 本机撤销和重做

只在用户授权完整本机控制及指定改动后使用。演奏台用 `"$BR" live '{"action":"undo"}'`，随后用 `"$BR" live '{"action":"redo"}'` 复原。录制中或有编辑面板时会拒绝，先结束录制和面板。制作台用 `studioStatus` 读取最新 revision，分别传给 `studioUndo` 或 `studioRedo`，过期版本会失败。每份历史最多 40 步，重做不执行脚本。邀请模式没有这些权限。

两个工作台通过本机控制启动播放时互斥。先停掉正在播放的一端。演奏录制中可查询状态、输入音符、明确发送停止请求，修改工程或重新开始会被拒绝。制作台命令使用 `studioStatus` 的最新 `revision`，请勿复用撤销前的令牌。
