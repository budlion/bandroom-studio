---
name: bandroom-studio
description: 通过 Bandroom 3 原生应用进行摇滚、古典及中西混合编配，编写 ABC、JS 或有限周期的 Strudel，调整吉他效果器蓝图、实录采样、AU 音源、卷积混响、速度与自动化，生成可播放的 WAV、分轨、谱面、MIDI、MusicXML、工程，或用可预览和撤销的事务控制本机制作台。用户请求写曲、改编、试听或操作 Bandroom 时使用。
---

# Bandroom Studio 3

把本目录 scripts/bandroom 的绝对路径记作 BR。公开版文档与 Skill 压缩包不含可执行程序。在 Apple 芯片 Mac 上使用原生 arm64 终端。按仓库 README 编译，或解压 3.2 的 macOS-arm64 包。设置环境变量 BANDROOM_BIN 指向 Bandroom.app/Contents/MacOS/Bandroom 的绝对路径。离线编曲无需打开窗口。

先用 `"$BR" capabilities` 核对 20 类动作及权限。若命令失败、schema 不为 1 或所需动作不存在，请停止并说明限制。清单不代表当前授权。受邀时只允许选区查询和单次提案，不能采纳、打开硬件或切换完整控制。

离线可用 `"$BR" studio --classify "轻奏"` 检查规则，识别出单个方向后才用 --plan-text。否定、未知或多意图请求须先澄清。两份已验证的提案可用 --compare 在新目录生成等响试听。不要把试听当成采纳。示例及限制见[制作台协议](references/production.md)。

使用编曲插件前检查 `"$BR" capabilities planning` 中存在 `studio --plugin`。对冻结的工程运行 `"$BR" studio --from frozen/project.json --scope 0 4 0 --plugin Art/Chamber-Pulse.plugin.json > pulse.json`，先确认输出文件名未占用。该命令只返回提案。文件最多 16 KiB、16 步、512 个音符改动。无选区或同时传 --out 会报错。不要自动安装、替用户采纳或改写学习进度。详见[制作台协议](references/production.md)。

处理 Strudel 时使用 3.2 的 Mac CLI 或对应源码构建的版本。开发版的工作区草稿仅保存在用户设备，CLI 只处理明确提供的文件。例子与拒绝条件见下文。先读[制作台协议](references/production.md)，按有限语法导入，预览通过再写入新目录。交付时区分导入原文和重新生成的音符。切勿将外部 .strudel 文件当作 --js 执行。可用 "$BR" studio --from pattern.strudel --cycles 2 --only project --out take 生成新工程。周期限 1–64，遇到不支持的表达式请返回诊断。不要用追加命令模拟覆盖关联轨。

只有用户在制作台选择「插入演奏」才会把本次录音加到现有编曲。脚本不能代替用户开启录音或操作此按钮。整曲导入可能替换当前工程。

给听众分享混音时用 `--only mix`。完整工程与 `--only audio` 都可能包含裁剪前的原始录音。对需要自然收尾的作品，可增加 `--tail 3`，以 audioSeconds 核对实际音频时长。

如果用户仅邀请提案，请在「工程 → 进阶工具 → AI 编曲」的五分钟授权内使用 `studioProposalContext` 和 `studioPropose`，详见[选区与提案协议](references/production.md)。本机服务只接收一份提案，试听、采纳和放弃由用户在应用里操作。不要切换到完整控制来绕过授权。离线使用冻结的工程和独立的 `--scope`，先展示差异和试听。分轨重混用 `--remix`，仅在用户需要源素材时交付。

1. 优先运行 `"$BR" catalog` 核对音域与乐器、效果器、房间和钢琴预设。7 和 8 号可用 --bank 载入单力度层实录，其余民乐默认采用模拟音色。按任务保留原始作品和录音。
2. 制作台使用 [3.0 脚本与事务](references/production.md) 和 [双吉他示例](references/duet.js)。`"$BR" studio --from demo` 可读取国风卡农。新建作品或继续编曲时先不带 --out 预览变化。处理文件请保留 sourceSHA256，改动前核对源版本。不要执行未经审阅的素材脚本或加载陌生插件。
3. 用 `"$BR" studio --from 工程.json --js 修改.js --expect "$hash" --out 新目录` 渲染。交付前检查 WAV 时长、LUFS、真峰值、音符与工程回读。根据需要提供可播放的混音、工程、脚本、谱面或分轨。MIDI 与 MusicXML 无法承载完整音色与混音。
4. 仅当任务涉及当前窗口时使用本机事务。先读 studioStatus，再做 studioPreview，核对改动范围和 revision 后用 studioApply。检测到版本变化时重新读取。应用必须主动开启本机控制，IPC 不接收脚本和文件路径。
5. 旧版演奏台使用 [band.* 与 ABC](references/score.md) 和 [演奏台远程接口](references/live.md)。旧工程通过 render 生成 song.json，再用 studio --from song.json 转入制作台。

### 本机撤销和重做

只在用户授权完整本机控制及指定改动后使用。演奏台用 `"$BR" live '{"action":"undo"}'`，随后用 `"$BR" live '{"action":"redo"}'` 复原。录制中或有编辑面板时会拒绝，先结束录制和面板。制作台用 `studioStatus` 读取最新 revision，分别传给 `studioUndo` 或 `studioRedo`，过期版本会失败。每份历史最多 40 步，重做不执行脚本。邀请模式没有这些权限。

3.2 中先核对 `studioStatus` 的 `projectID`、`canUndo`、`canRedo`，使用最新 `revision`，循环变化也会令旧请求失效。`studioSave` 返回 `queued` 仅表示排队。两端播放互斥，录制时禁止通过其他编辑请求打断录制。
