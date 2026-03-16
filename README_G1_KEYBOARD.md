# G1 29DoF 键盘控制 Sim2Sim 部署指南

本文档介绍如何使用官方 C++ `g1_ctrl` + 官方 MuJoCo C++ simulator 实现键盘控制的 G1 机器人仿真。

## 系统要求

- **操作系统**: Ubuntu 20.04/22.04 (x86_64)
- **注意**: ARM64/aarch64 架构存在兼容性问题，建议使用 x86_64

---

## 一、环境准备

### 1.1 创建工作目录

```bash
mkdir -p ~/robot_ws
cd ~/robot_ws
```

### 1.2 安装系统依赖

```bash
sudo apt update
sudo apt install -y \
  build-essential cmake git pkg-config \
  libyaml-cpp-dev libboost-all-dev libeigen3-dev \
  libspdlog-dev libfmt-dev libglfw3-dev \
  python3-pip
```

---

## 二、安装 unitree_sdk2

**重要**: 必须安装到 `/usr/local`，因为 `g1_29dof` 的 CMakeLists.txt 中 DDS 头文件路径写死为 `/usr/local/include/ddscxx`。

```bash
cd ~/robot_ws
git clone https://github.com/unitreerobotics/unitree_sdk2.git
cd unitree_sdk2
mkdir build && cd build
cmake .. -DBUILD_EXAMPLES=OFF
make -j$(nproc)
sudo make install
sudo ldconfig
```

验证安装:
```bash
ls /usr/local/include/ddscxx  # 应该存在
ls /usr/local/include/iceoryx  # 应该存在
```

---

## 三、安装 MuJoCo

### 3.1 下载 MuJoCo 3.3.6

```bash
# 创建 MuJoCo 目录
mkdir -p ~/.mujoco
cd ~/.mujoco

# 下载 MuJoCo 3.3.6 for Linux
wget https://github.com/google-deepmind/mujoco/releases/download/3.3.6/mujoco-3.3.6-linux-x86_64.tar.gz

# 解压
tar -xzf mujoco-3.3.6-linux-x86_64.tar.gz

# 清理压缩包
rm mujoco-3.3.6-linux-x86_64.tar.gz

# 验证
ls ~/.mujoco/mujoco-3.3.6
```

### 3.2 编译 unitree_mujoco

```bash
cd ~/robot_ws
git clone https://github.com/unitreerobotics/unitree_mujoco.git

# 创建 MuJoCo 软链接
cd ~/robot_ws/unitree_mujoco/simulate
ln -s ~/.mujoco/mujoco-3.3.6 mujoco

# 编译
mkdir build && cd build
cmake ..
make -j$(nproc)
```

### 3.3 配置 MuJoCo

编辑 `~/robot_ws/unitree_mujoco/simulate/config.yaml`:

```bash
nano ~/robot_ws/unitree_mujoco/simulate/config.yaml
```

确保内容为:

```yaml
robot: "g1"
robot_scene: "scene_29dof.xml"
domain_id: 0
interface: "lo"

use_joystick: 0
joystick_type: "xbox"
joystick_device: "/dev/input/js0"
joystick_bits: 16

print_scene_information: 1
enable_elastic_band: 1
```

**参数说明**:
- `domain_id: 0`: DDS 域 ID，需与控制器一致
- `interface: "lo"`: 使用本地回环网络 (sim2sim)
- `enable_elastic_band: 1`: 启用虚拟挂带（机器人"悬空"是正常现象）

---

## 四、安装 unitree_rl_lab

```bash
cd ~/robot_ws
git clone https://github.com/unitreerobotics/unitree_rl_lab.git
```

### 4.1 文件结构

```
~/robot_ws/unitree_rl_lab/
├── deploy/
│   ├── robots/
│   │   └── g1_29dof/
│   │       ├── config/
│   │       │   └── policy/
│   │       │       └── velocity/
│   │       │           └── v0/
│   │       │               ├── params/
│   │       │               │   └── deploy.yaml    # 配置文件
│   │       │               └── exported/
│   │       │                   └── policy.onnx    # 策略模型
│   │       ├── CMakeLists.txt
│   │       └── src/
│   ├── include/
│   │   └── FSM/
│   │       └── FSMState.h                        # FSM 状态切换
│   └── thirdparty/
│       └── onnxruntime-linux-x64-1.22.0/
```

### 4.2 策略文件路径

官方 policy.onnx 位置:
```
/home/wufy/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/exported/policy.onnx
```

官方 deploy.yaml 位置:
```
/home/wufy/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/params/deploy.yaml
```

### 4.3 使用自定义策略

如需使用自己的 ONNX 模型:

```bash
# 假设你的文件在 ~/my_policy/
cp ~/my_policy/policy.onnx \
  ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/exported/policy.onnx

cp ~/my_policy/deploy.yaml \
  ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/params/deploy.yaml
```

**重要**: `policy.onnx` 和 `deploy.yaml` 必须来自同一次导出，否则会导致策略失败！

---

## 五、代码修改

### 5.1 修改 deploy.yaml - 启用键盘速度命令

编辑文件:
```bash
nano ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/params/deploy.yaml
```

找到 `observations` 部分，将 `velocity_commands` 改为 `keyboard_velocity_commands`:

```yaml
observations:
  base_ang_vel:
    params: {}
    clip: null
    scale: [0.2, 0.2, 0.2]
    history_length: 5

  projected_gravity:
    params: {}
    clip: null
    scale: [1.0, 1.0, 1.0]
    history_length: 5

  keyboard_velocity_commands:  # 原来是 velocity_commands
    params: {command_name: base_velocity}
    clip: null
    scale: [1.0, 1.0, 1.0]
    history_length: 5

  joint_pos_rel:
    params: {}
    clip: null
    scale: [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
      1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
    history_length: 5
  # ... 其他观测项保持不变
```

### 5.2 修改 FSMState.h - 添加键盘状态切换

编辑文件:
```bash
nano ~/robot_ws/unitree_rl_lab/deploy/include/FSM/FSMState.h
```

**关键修改**: 确保类型定义使用 `_t` 后缀:

```cpp
static std::unique_ptr<LowCmd_t> lowcmd;    // 注意是 LowCmd_t，不是 LowCmd
static std::shared_ptr<LowState_t> lowstate; // 注意是 LowState_t，不是 LowState
static std::shared_ptr<Keyboard> keyboard;
```

完整的 FSMState.h 文件内容见下文附录。

---

## 六、编译 g1_ctrl

```bash
cd ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof
mkdir build && cd build
cmake ..
make -j$(nproc)
```

### 编译错误排查

| 错误信息 | 原因 | 解决方案 |
|---------|------|---------|
| 找不到 `ddscxx` 头文件 | unitree_sdk2 未正确安装到 `/usr/local` | 重新安装 SDK2 |
| 找不到 `libonnxruntime.so` | 运行时库路径问题 | 设置 `LD_LIBRARY_PATH` |
| C++ 类型错误 | 缺少 `_t` 后缀 | 修改为 `LowCmd_t` / `LowState_t` |

---

## 七、运行

### 7.1 设置环境变量

```bash
# ONNX Runtime 运行时库路径
export LD_LIBRARY_PATH=~/robot_ws/unitree_rl_lab/deploy/thirdparty/onnxruntime-linux-x64-1.22.0/lib:$LD_LIBRARY_PATH
```

建议添加到 `~/.bashrc`:
```bash
echo 'export LD_LIBRARY_PATH=~/robot_ws/unitree_rl_lab/deploy/thirdparty/onnxruntime-linux-x64-1.22.0/lib:$LD_LIBRARY_PATH' >> ~/.bashrc
source ~/.bashrc
```

### 7.2 启动顺序

**终端 A - 启动 MuJoCo 仿真器**:

```bash
cd ~/robot_ws/unitree_mujoco/simulate/build
./unitree_mujoco
```

**终端 B - 启动 g1_ctrl 控制器**:

```bash
cd ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/build
./g1_ctrl --network lo
```

### 7.3 操作流程

| 步骤 | 焦点位置 | 按键 | 效果 |
|-----|---------|-----|-----|
| 1 | g1_ctrl 终端 | `1` | 从 Passive 进入 FixStand |
| 2 | MuJoCo 窗口 | `8` | 机器人落地（挂带放下） |
| 3 | g1_ctrl 终端 | `2` | 进入 Velocity 模式 |
| 4 | MuJoCo 窗口 | `9` | 释放挂带 |
| 5 | g1_ctrl 终端 | `W/S/A/D/Q/E` | 速度控制 |

---

## 八、键盘控制说明

### 8.1 状态切换键 (在 g1_ctrl 终端按)

| 按键 | 功能 |
|-----|-----|
| `0` | 切换到 Passive 模式 |
| `1` | 切换到 FixStand 模式 |
| `2` | 切换到 Velocity 模式 |

### 8.2 速度控制键 (在 g1_ctrl 终端按，需要按住)

| 按键 | 功能 |
|-----|-----|
| `W` | 前进 |
| `S` | 后退 |
| `A` | 左移 |
| `D` | 右移 |
| `Q` | 左转 |
| `E` | 右转 |

**注意**: 速度键需要**按住**才能持续发送命令，松开即停止。

### 8.3 挂带控制键 (在 MuJoCo 窗口按)

| 按键 | 功能 |
|-----|-----|
| `7` | 放下挂带 |
| `8` | 吊起挂带（机器人悬空） |
| `9` | 启用/释放挂带 |

---

## 九、常见问题

### Q1: 机器人一直被吊着怎么办？

**A**: 这是 `enable_elastic_band: 1` 的正常现象。在 MuJoCo 窗口中:
1. 按 `8` 让机器人落地
2. 按 `9` 释放挂带

### Q2: g1_ctrl 一直显示 "Waiting for connection"

**A**: 检查以下几点:
```bash
# 1. 确认 MuJoCo config.yaml
cat ~/robot_ws/unitree_mujoco/simulate/config.yaml
# 应该有: domain_id: 0, interface: "lo"

# 2. 确认 g1_ctrl 启动参数
./g1_ctrl --network lo  # 必须指定 --network lo

# 3. 检查防火墙
sudo ufw status  # 应该关闭或允许本地通信
```

### Q3: 按 W 没有反应

**A**: 检查:
1. 焦点是否在 g1_ctrl 终端（不是 MuJoCo 窗口）
2. 是否已进入 Velocity 模式（按 `2`）
3. 是否按住按键（不是点一下）

### Q4: 换成自己的 ONNX 模型后机器人摔倒

**A**: 确保 `policy.onnx` 和 `deploy.yaml` 来自同一次导出。检查:
- 动作缩放 (`actions.scale`)
- 动作偏置 (`actions.offset`)
- 观测配置 (`observations`)
- 历史长度 (`history_length`)

### Q5: 编译时找不到 DDS 头文件

**A**: 确认 unitree_sdk2 安装位置:
```bash
ls /usr/local/include/ddscxx
ls /usr/local/include/iceoryx
```

如果不存在，重新安装 SDK2:
```bash
cd ~/robot_ws/unitree_sdk2/build
sudo make install
sudo ldconfig
```

---

## 十、附录

### A. 完整的 FSMState.h 文件

文件路径: `~/robot_ws/unitree_rl_lab/deploy/include/FSM/FSMState.h`

```cpp
#pragma once
#include "Types.h"
#include "param.h"
#include "FSM/BaseState.h"
#include "isaaclab/devices/keyboard/keyboard.h"
#include "unitree_joystick_dsl.hpp"

class FSMState : public BaseState {
public:
    FSMState(int state, std::string state_string) : BaseState(state, state_string) {
        spdlog::info("Initializing State_{} ...", state_string);

        auto transitions = param::config["FSM"][state_string]["transitions"];
        if (transitions) {
            auto transition_map = transitions.as<std::map<std::string, std::string>>();
            for (auto it = transition_map.begin(); it != transition_map.end(); ++it) {
                std::string target_fsm = it->first;
                if (!FSMStringMap.right.count(target_fsm)) {
                    spdlog::warn("FSM State_'{}' not found in FSMStringMap!", target_fsm);
                    continue;
                }
                int fsm_id = FSMStringMap.right.at(target_fsm);
                std::string condition = it->second;
                unitree::common::dsl::Parser p(condition);
                auto ast = p.Parse();
                auto func = unitree::common::dsl::Compile(*ast);
                registered_checks.emplace_back(
                    std::make_pair(
                        [func]() -> bool { return func(FSMState::lowstate->joystick); },
                        fsm_id));
            }
        }

        // keyboard shortcuts
        if (FSMStringMap.right.count("FixStand")) {
            registered_checks.emplace_back(
                std::make_pair(
                    []() -> bool {
                        return keyboard && keyboard->key() == "1" && keyboard->on_pressed;
                    },
                    FSMStringMap.right.at("FixStand")));
        }

        if (FSMStringMap.right.count("Velocity")) {
            registered_checks.emplace_back(
                std::make_pair(
                    []() -> bool {
                        return keyboard && keyboard->key() == "2" && keyboard->on_pressed;
                    },
                    FSMStringMap.right.at("Velocity")));
        }

        if (FSMStringMap.right.count("Passive")) {
            registered_checks.emplace_back(
                std::make_pair(
                    []() -> bool {
                        return keyboard && keyboard->key() == "0" && keyboard->on_pressed;
                    },
                    FSMStringMap.right.at("Passive")));
        }

        // timeout -> passive
        registered_checks.emplace_back(
            std::make_pair(
                []() -> bool { return lowstate->isTimeout(); },
                FSMStringMap.right.at("Passive")));
    }

    void pre_run() {
        lowstate->update();
        if (keyboard) keyboard->update();
    }

    void post_run() {
        lowcmd->unlockAndPublish();
    }

    static std::unique_ptr<LowCmd_t> lowcmd;
    static std::shared_ptr<LowState_t> lowstate;
    static std::shared_ptr<Keyboard> keyboard;
};
```

### B. 完整的 deploy.yaml 文件

文件路径: `~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/params/deploy.yaml`

```yaml
joint_ids_map: [0, 6, 12, 1, 7, 13, 2, 8, 14, 3, 9, 15, 22, 4, 10, 16, 23, 5, 11,
  17, 24, 18, 25, 19, 26, 20, 27, 21, 28]
step_dt: 0.02
stiffness: [100.0, 100.0, 100.0, 150.0, 40.0, 40.0, 100.0, 100.0, 100.0, 150.0, 40.0,
  40.0, 200.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0,
  40.0, 40.0, 40.0, 40.0]
damping: [2.0, 2.0, 2.0, 4.0, 2.0, 2.0, 2.0, 2.0, 2.0, 4.0, 2.0, 2.0, 5.0, 5.0, 5.0,
  1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
default_joint_pos: [-0.1, -0.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.3, 0.3,
  0.3, -0.2, -0.2, 0.25, -0.25, 0.0, 0.0, 0.0, 0.0, 0.97, 0.97, 0.15, -0.15, 0.0,
  0.0, 0.0, 0.0]
commands:
  base_velocity:
    ranges:
      lin_vel_x: [-0.5, 1.0]
      lin_vel_y: [-0.3, 0.3]
      ang_vel_z: [-0.2, 0.2]
      heading: null
actions:
  JointPositionAction:
    clip: null
    joint_names: [.*]
    scale: [0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25,
      0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25,
      0.25, 0.25, 0.25, 0.25]
    offset: [-0.1, -0.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.3, 0.3, 0.3, -0.2,
      -0.2, 0.25, -0.25, 0.0, 0.0, 0.0, 0.0, 0.97, 0.97, 0.15, -0.15, 0.0, 0.0, 0.0,
      0.0]
    joint_ids: null
observations:
  base_ang_vel:
    params: {}
    clip: null
    scale: [0.2, 0.2, 0.2]
    history_length: 5
  projected_gravity:
    params: {}
    clip: null
    scale: [1.0, 1.0, 1.0]
    history_length: 5
  keyboard_velocity_commands:
    params: {command_name: base_velocity}
    clip: null
    scale: [1.0, 1.0, 1.0]
    history_length: 5
  joint_pos_rel:
    params: {}
    clip: null
    scale: [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
      1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
    history_length: 5
  joint_vel_rel:
    params: {}
    clip: null
    scale: [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05,
      0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05,
      0.05, 0.05, 0.05, 0.05]
    history_length: 5
  last_action:
    params: {}
    clip: null
    scale: [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
      1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
    history_length: 5
```

### C. 快速命令汇总

```bash
# === 环境准备 ===
sudo apt update && sudo apt install -y build-essential cmake git pkg-config \
  libyaml-cpp-dev libboost-all-dev libeigen3-dev libspdlog-dev libfmt-dev libglfw3-dev python3-pip

# === 安装 SDK2 ===
cd ~/robot_ws && git clone https://github.com/unitreerobotics/unitree_sdk2.git
cd unitree_sdk2 && mkdir build && cd build && cmake .. -DBUILD_EXAMPLES=OFF && make -j$(nproc) && sudo make install && sudo ldconfig

# === 安装 MuJoCo ===
cd ~/robot_ws && git clone https://github.com/unitreerobotics/unitree_mujoco.git
mkdir -p ~/.mujoco && cd ~/.mujoco && wget https://github.com/google-deepmind/mujoco/releases/download/3.3.6/mujoco-3.3.6-linux-x86_64.tar.gz && tar -xzf mujoco-3.3.6-linux-x86_64.tar.gz && rm mujoco-3.3.6-linux-x86_64.tar.gz
cd ~/robot_ws/unitree_mujoco/simulate && ln -s ~/.mujoco/mujoco-3.3.6 mujoco && mkdir build && cd build && cmake .. && make -j$(nproc)

# === 安装 RL Lab ===
cd ~/robot_ws && git clone https://github.com/unitreerobotics/unitree_rl_lab.git

# === 编译 g1_ctrl ===
cd ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof && mkdir build && cd build && cmake .. && make -j$(nproc)

# === 运行 ===
# 终端 A:
cd ~/robot_ws/unitree_mujoco/simulate/build && ./unitree_mujoco
# 终端 B:
export LD_LIBRARY_PATH=~/robot_ws/unitree_rl_lab/deploy/thirdparty/onnxruntime-linux-x64-1.22.0/lib:$LD_LIBRARY_PATH
cd ~/robot_ws/unitree_rl_lab/deploy/robots/g1_29dof/build && ./g1_ctrl --network lo
```

---

## 参考链接

- [unitree_rl_lab GitHub](https://github.com/unitreerobotics/unitree_rl_lab)
- [unitree_mujoco GitHub](https://github.com/unitreerobotics/unitree_mujoco)
- [unitree_sdk2 GitHub](https://github.com/unitreerobotics/unitree_sdk2)
- [MuJoCo 官网](https://mujoco.org/)
